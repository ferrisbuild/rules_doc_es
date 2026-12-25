# Módulo 1: El modelo mental

Toda la evidencia de este documento se ejecutó en Bazel 9.3.1, macOS arm64, con el workspace de `ejercicio/`.

## 0. Por qué un mantenedor empieza aquí

La mayoría de bugs en rulesets no son errores de API. Son errores de fase: alguien intenta leer un archivo durante el análisis, alguien asume que un `File` existe cuando solo fue declarado, alguien mete una ruta absoluta en una línea de comandos y rompe el cache remoto para todo el equipo. La API de Bazel es grande; el modelo mental es pequeño. Si el modelo está bien, la API se deduce.

## 1. Las tres fases

```
   BUILD / .bzl          rule impl + ctx             comandos
   ───────────▶  LOADING  ─────────▶  ANALYSIS  ─────────▶  EXECUTION
   produce:      Package              ConfiguredTarget        archivos en
                 Target               Providers               bazel-out/
                 (sin configuración)  Action (declarada,      ActionResult
                                       no ejecutada)
   I/O:          lee BUILD y .bzl     NINGUNO sobre fuentes   lee inputs,
                                                              escribe outputs
```

**Loading.** Bazel parsea un archivo BUILD, resuelve sus `load()` evaluando los `.bzl` (cada `.bzl` se evalúa una sola vez por repositorio y se congela), ejecuta las llamadas a reglas y macros, y produce un `Package`: un conjunto de `Target`. Un `Target` es una instancia de regla con sus atributos crudos: labels como strings todavía sin resolver a nada. Las macros legacy se ejecutan aquí; su "magia" es simplemente código Starlark que llama a reglas antes de que el paquete se cierre.

**Analysis.** Para cada par (label, configuración) que el build necesita, Bazel crea un `ConfiguredTarget`: resuelve los atributos de tipo label a los `ConfiguredTarget` de las dependencias, resuelve toolchains, y llama a tu función de implementación con `ctx`. Tu función devuelve providers y, como efecto lateral registrado en `ctx.actions`, declara acciones. No se ejecuta nada. No se lee ningún archivo fuente. `ctx.actions.declare_file` no crea un archivo: crea una promesa.

**Execution.** Bazel toma el conjunto de outputs pedidos, camina el grafo de acciones hacia atrás, y para cada acción comprueba el cache de acciones local, luego el disk cache o el cache remoto, y solo entonces la ejecuta mediante una estrategia (sandbox, worker, remoto, local).

**Skymeld.** Desde Bazel 7 las fases de análisis y ejecución están fusionadas por defecto: una acción puede empezar a ejecutarse antes de que termine el análisis de otros targets. Esto cambia una intuición vieja: "Analyzing" y "Building" ya no son etapas secuenciales en la salida de consola. Para un mantenedor lo relevante es que errores de análisis pueden aparecer *después* de que ya se ejecutaron acciones.

## 2. Skyframe: el grafo funcional memoizado

Bazel no tiene "fases" como pasos de un script. Tiene un motor de evaluación llamado Skyframe, y las fases son solo familias de nodos en ese grafo.

```
            SkyKey ──────▶ SkyFunction ──────▶ SkyValue
   "paquete //docs"      evalúa BUILD           Package{base, fases, ...}
        │ depende de
        ├─▶ BzlLoad("//docs:defs.bzl") ──▶ módulo congelado
        ├─▶ FileValue("docs/BUILD.bazel") ──▶ digest
        └─▶ Glob(...)

   ConfiguredTarget(//docs:manual, cfg=2d89340)
        ├─▶ ConfiguredTarget(//docs:fases, cfg=2d89340)
        ├─▶ ConfiguredTarget(//tools:concat.sh, cfg=exec)
        └─▶ ToolchainResolution(...)
```

Tres propiedades que explican el 90% del comportamiento que verás:

1. **Memoización.** Cada `SkyValue` se calcula una vez y se guarda en memoria del servidor de Bazel. Por eso el servidor persiste entre invocaciones: es la memoria viva del grafo.
2. **Invalidación por dependencias.** Cuando un archivo cambia, Bazel marca sucio su `FileValue` y transitivamente todo lo que dependió de él. Si editas `defs.bzl`, se invalida su `BzlLoadValue`, luego todos los `Package` que lo cargan, luego todos los `ConfiguredTarget` de esos paquetes. Un `.bzl` monolítico cargado por 300 BUILD files convierte cada edición en 300 reevaluaciones de paquete. Granularidad de `.bzl` es rendimiento.
3. **El analysis cache es global por configuración.** Cambiar una opción de build que afecta a la configuración descarta el analysis cache entero ("Build option X has changed, discarding analysis cache"). Las transiciones no lo descartan: lo multiplican. Esto es el módulo 8.

## 3. Qué es una regla, en términos de tipos

```
rule(impl, attrs)      ──▶  RuleClass            (resultado de evaluar el .bzl)
RuleClass(name=..., …) ──▶  Target               (loading: instancia en un Package)
Target × Configuration ──▶  ConfiguredTarget     (analysis: impl(ctx) → [Provider])
impl(ctx) side effects ──▶  Action[]             (analysis: declaradas en ctx.actions)
Action × inputs        ──▶  outputs en bazel-out (execution)
```

La función de implementación tiene una firma moral:

```
impl : (atributos resueltos, providers de deps, configuración, toolchains) → (providers, acciones)
```

Es una función pura. No puede hacer I/O. No puede ver el reloj. Su único canal hacia el mundo es declarar acciones cuya línea de comandos y entorno quedan fijados en el análisis. Si mantienes esta pureza en la cabeza, nunca intentarás abrir un archivo en `impl`, y entenderás por qué cosas como "leer la versión de un `package.json` en análisis" requieren o bien una repository rule (fase de carga de repos) o bien una acción.

Evidencia en cquery. Fíjate en el hash de configuración entre paréntesis y en `(null)` para los archivos fuente, que no tienen configuración:

```
$ bazel cquery 'deps(//docs:manual)'
//docs:manual (2d89340)
//docs:fases (2d89340)
//tools:concat.sh (null)
//docs:skyframe (2d89340)
//docs:base (2d89340)
//content:02_fases.md (null)
//content:03_skyframe.md (null)
//content:01_intro.md (null)
@bazel_tools//tools:host_platform (c07488d)
```

### Target y configured target no son lo mismo

Un **target** es lo que deja la fase de carga: una etiqueta y sus atributos crudos. Una **configuración** es el conjunto completo de opciones con las que se construye algo (modo de compilación, plataforma, flags de Starlark); Bazel la resume en un hash. Un **configured target** es el par de los dos, y es la unidad con la que trabaja el análisis: la implementación se llama una vez por par, no una vez por etiqueta.

`query` trabaja sobre targets y no sabe de configuraciones. `cquery` trabaja sobre configured targets y por eso imprime el hash. Medido en el ejercicio (Bazel 9.3.1, macOS arm64):

```
$ bazel query //docs:manual
//docs:manual
$ bazel cquery //docs:manual
//docs:manual (2d89340)
$ bazel cquery //docs:manual -c opt
//docs:manual (7e2fa55)
$ bazel cquery //docs:manual -c opt --output=files
bazel-out/darwin_arm64-opt/bin/docs/manual.md
```

La etiqueta es la misma y el BUILD no cambió, pero `//docs:manual (7e2fa55)` es otro configured target: otra llamada a `_doc_bundle_impl`, sus propios providers, sus propias acciones y su propio directorio (`darwin_arm64-opt` en vez de `darwin_arm64-fastbuild`). Al construirlo con `-c opt`, la acción `DocConcat` corre de nuevo en el sandbox aunque el `manual.md` de `fastbuild` ya existía.

Tres consecuencias que vuelven en todo el curso:

- Un provider, una acción o una ruta de salida pertenecen a un configured target, nunca a una etiqueta a secas. "Qué devuelve `//docs:manual`" no tiene respuesta sin decir en qué configuración.
- En este ejemplo las dos configuraciones no conviven: cambiar `-c` en la línea de comandos descarta el analysis cache (`Build option --compilation_mode has changed, discarding analysis cache`). Con una transición sí conviven en el mismo build, y el mismo target se analiza y se construye dos veces. Eso es el módulo 8.
- Los archivos fuente salen con `(null)` porque no tienen configuración: un `.md` es el mismo en `opt` y en `fastbuild`.

Y el provider que tu regla devolvió, leído sin ejecutar nada:

```
$ bazel cquery //docs:fases --output=starlark \
    --starlark:expr='[f.short_path for f in providers(target)["//docs:defs.bzl%DocInfo"].transitive_docs.to_list()]'
["content/01_intro.md", "content/02_fases.md"]
```

Un provider se identifica por `archivo.bzl%Nombre`. Esa es su identidad real en Bazel, no el nombre de la variable.

## 4. Files y rutas

Un `File` es un handle, no un archivo. Tiene `is_source`, `path`, `short_path`, `root`, `owner`, `extension`, `dirname`, `basename`.

```
source:   content/01_intro.md
          path = short_path = "content/01_intro.md"      root.path = ""

derived:  bazel-out/darwin_arm64-fastbuild/bin/docs/manual.md
          path       = "bazel-out/darwin_arm64-fastbuild/bin/docs/manual.md"
          short_path = "docs/manual.md"
          root.path  = "bazel-out/darwin_arm64-fastbuild/bin"
```

`path` es relativo al *exec root*, el directorio desde el que corren todas las acciones. `short_path` es relativo al árbol de runfiles y es lo que usa un binario en tiempo de ejecución. Para un archivo fuente del repo principal coincide con `path`; para uno de un repo externo, `path` empieza por `external/<repo>/` y `short_path` por `../<repo>/` (medido el 2026-12-22 en el ejercicio del módulo 6: `@glos//:terminos.md` da `path = external/glosario+/terminos.md` y `short_path = ../glosario+/terminos.md`). Confundirlos es el bug número uno en reglas que generan scripts. El segmento `darwin_arm64-fastbuild` codifica la configuración; cuando una transición cambia la configuración, aparece un sufijo con hash, y por eso dos targets "iguales" pueden compilarse dos veces en directorios distintos.

El exec root es un directorio absoluto bajo el output base (`bazel info execution_root`). Es diferente en cada máquina. Cualquier ruta absoluta que termine en una línea de comandos envenena la clave de acción para el cache remoto.

## 5. La clave de acción: Bazel confía, no verifica

Esto es lo que aquery muestra de la única acción del ejercicio:

```
action 'Concatenando //docs:manual'
  Mnemonic: DocConcat
  Target: //docs:manual
  Configuration: darwin_arm64-fastbuild
  Execution platform: @@platforms//host:host
  ActionKey: 88b20bfb59b4902464c1fd5278e15cfcbfc661840f6f9e074fe84b4230ba75a5
  Inputs: [content/01_intro.md, content/02_fases.md, content/03_skyframe.md, tools/concat.sh]
  Outputs: [bazel-out/darwin_arm64-fastbuild/bin/docs/manual.md]
  Command Line: (exec tools/concat.sh \
    bazel-out/darwin_arm64-fastbuild/bin/docs/manual.md \
    content/01_intro.md \
    content/02_fases.md \
    content/03_skyframe.md)
```

La identidad de una acción tiene dos capas. El `ActionKey` que imprime aquery resume lo que la regla declaró: la línea de comandos, las variables de entorno declaradas, las rutas de los outputs, el mnemonic y metadatos de ejecución. A eso Bazel le suma, al consultar sus caches, el digest de contenido de cada input (contenido, no mtime). El contenido de los inputs no está dentro del `ActionKey`: medido el 2026-12-22, el valor de arriba es el mismo con dos contenidos distintos de `content/03_skyframe.md`, y aun así la acción se reejecuta al editarlo. El módulo 5 desarrolla las dos capas. Verificado en 9.3.1: cambiar `progress_message` no altera la clave; cambiar `mnemonic` sí. Renombrar un mnemonic en un release hace que la acción se reejecute en la máquina de cada usuario (cache de acciones local). No invalida el disk cache: medido el 2026-12-22 sobre el ejercicio del módulo 5, tras renombrar solo el mnemonic el `ActionKey` cambia, el digest del spawn en el execution log es el mismo y el build da `1 disk cache hit`. Contra un remoto real tampoco: medido el 2026-12-23 con un FerrisBuild local (caché y ejecución remotas), tras renombrar solo el mnemonic el build da `1 remote cache hit`.

Lo que NO entra en la clave: todo lo que la acción haga sin declararlo. El ejercicio incluye `//docs:manual_impuro`, cuyo script escribe `date +%s` en la salida. Observa:

```
$ bazel build //docs:manual_impuro      → 1 darwin-sandbox
<!-- generado en 1793341905 -->
$ bazel build //docs:manual_impuro      → 1 internal (cache hit)
<!-- generado en 1793341905 -->
$ bazel clean && bazel build //docs:manual_impuro
INFO: 2 processes: 1 disk cache hit, 1 internal.
<!-- generado en 1793341905 -->
```

Tras `bazel clean` el timestamp sigue siendo el mismo porque el build usa un disk cache (en la máquina de la medición, `--disk_cache` está en `~/.bazelrc`) y la clave no cambió. Bazel no ejecutó el script. Nunca compara la salida con nada: compara la clave. Tres consecuencias para un mantenedor:

1. **No determinismo no se detecta localmente.** Se detecta cuando dos máquinas con la misma clave producen bytes distintos y el cache remoto entrega el de la otra. Los bugs "solo falla en CI" nacen aquí.
2. **Inputs no declarados son invisibles.** Si el script lee `/usr/local/lib/algo`, cambiar ese archivo no invalida nada. El sandbox mitiga pero en macOS el sandbox permite leer casi todo el sistema de archivos.
3. **Un entorno heredado da una identidad distinta en cada máquina.** Con `--incompatible_strict_action_env` el `PATH` es fijo. Sin él, una acción con `use_default_shell_env = True` recibe el `PATH` de quien lanza el build. Medido el 2026-12-22 sobre el ejercicio del módulo 5 con dos `PATH` distintos: el `ActionKey` de `aquery` es el mismo, el digest del spawn cambia, y la acción se reejecuta.

En el protocolo de ejecución remota el equivalente es el mensaje `Action`: digest del `Command` (argumentos, entorno, rutas de salida, plataforma) más el digest del árbol Merkle de inputs. Misma idea, otra codificación.

## 6. Caja de herramientas forense por fase

| Pregunta | Herramienta | Fase |
|---|---|---|
| ¿Qué targets existen y qué atributos tienen? | `bazel query` | loading |
| ¿Qué providers devolvió un target en una configuración? | `bazel cquery --output=starlark` | analysis |
| ¿Qué acciones, inputs, línea de comandos y clave? | `bazel aquery` | analysis (grafo de acciones) |
| ¿Por qué se reejecutó esta acción? | `--explain=f --verbose_explanations` | execution |
| ¿Dónde está el exec root y el output base? | `bazel info` | servidor |
| ¿Cuánto ocupa el grafo en memoria? | `bazel dump --skyframe=summary` | servidor |
| ¿Dónde se va el tiempo? | `--profile=f` y `bazel analyze-profile` | todas |
| ¿Qué función Starlark es lenta? | `--starlark_cpu_profile=f` | loading y analysis |

`--explain` en el rebuild no-op del ejercicio solo lista `BazelWorkspaceStatusAction` con "unconditional execution is requested". Esa acción corre siempre; es la que produce `stable-status.txt`. Todo lo demás, silencio: nada cambió.

## 7. Curiosidades de versión que tocan este módulo

Verificado en 9.3.1 en esta máquina:

- `sh_binary` ya no es nativo. Un BUILD con `sh_binary` sin `rules_shell` falla con "name 'sh_binary' is not defined". Por eso el ejercicio usa un archivo fuente ejecutable como `executable` de la acción, sin depender de ningún ruleset.
- La plataforma de ejecución por defecto es `@@platforms//host:host`, no `@local_config_platform//:host` como en versiones anteriores.
- Los nombres canónicos de repositorio usan `+` como separador (`rules_python+`). En Bazel 7 era `~`. Cualquier código que parsee nombres canónicos es un bug latente entre versiones.
- `--repo_contents_cache` es un cache de contenidos de repositorios externos nuevo en la serie 9. Lo veremos en el módulo 11.
- WORKSPACE no existe en Bazel 9. El ejercicio solo tiene `MODULE.bazel`.

Conocido pero no verificado hoy en esta máquina:

- Skymeld está activo por defecto desde Bazel 7.0.
- Bazel 7 introdujo soporte opcional de BLAKE3 como función de digest; el default sigue siendo SHA-256. Confírmalo con `bazel help build | grep digest_function` antes de confiar en esta afirmación.

## 8. Preguntas del módulo

Respóndelas por escrito antes de pasar al ejercicio. Las dudas se discuten en los issues del repositorio del curso.

1. `doc_library` no registra ninguna acción. ¿Entonces qué produce `bazel build //docs:fases`? Predice la salida de consola antes de ejecutarlo y luego verifica.
2. Si cambias el `progress_message` de la acción, ¿cambia el `ActionKey`? ¿Y si cambias el `mnemonic`? Predice, luego ejecuta aquery dos veces y compara.
3. ¿Por qué `tools/concat.sh` aparece en `Inputs` de la acción aunque no está en `inputs =`? ¿Qué pasaría en RBE si no fuera así?
4. El attr `concat` tiene `cfg = "exec"`. En este ejercicio el host y el target son la misma plataforma. Describe un escenario concreto donde `cfg = "target"` en ese atributo haría que el build falle o que el cache remoto se fragmente.
5. `DocInfo.transitive_docs` usa `order = "postorder"`. ¿Qué ocurre si `doc_bundle` lo fusiona con `order = "preorder"`? Pruébalo. ¿Qué orden usarías para un linker y por qué?
6. Explica paso a paso qué nodos de Skyframe se invalidan al editar `content/03_skyframe.md` y por qué `//docs:fases` no se reanaliza. Luego explica qué se invalida al editar `docs/defs.bzl`.
7. Diseña un test, aunque solo en pseudocódigo, que detecte `//docs:manual_impuro` como no determinista. Pista: no es un test de análisis.

## 9. Ejercicio

Ve a `ejercicio/README.md`.
