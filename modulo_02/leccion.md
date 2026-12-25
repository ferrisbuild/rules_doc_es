# Módulo 2: Starlark a fondo

Todo lo afirmado aquí está verificado en Bazel 9.3.1 sobre `ejercicio/`, salvo donde se dice lo contrario. El ejercicio son trece katas; cada sección cita la suya.

## 0. Por qué Starlark es así

Starlark es Python recortado por tres requisitos de Bazel. Cada rareza sale de uno:

- **Paralelismo sin locks.** Miles de BUILD y de targets se evalúan en hilos distintos compartiendo los mismos `.bzl`. Solución: lo compartido es inmutable (*freeze*).
- **Terminación.** Una evaluación que no acaba cuelga el build. Solución: sin recursión, sin `while`.
- **Determinismo.** El resultado se cachea y se compara por contenido. Solución: orden de iteración definido para dict y set.


## 1. Freeze: quién es dueño de un valor (katas 01 y 02)

Cada evaluación (un `.bzl`, un BUILD, una implementación de regla) crea sus valores mutables. Cuando termina, todo lo alcanzable desde su resultado se congela, de forma transitiva y definitiva.

```python
REGISTRO = ["a"]
REGISTRO.append("b")        # bien: el módulo aún se está evaluando

def registrar(nombre):
    REGISTRO.append(nombre)

registrar("c")              # bien: mismo motivo
```

Llamar a `registrar` después, desde un BUILD o desde una implementación:

```
	File "katas/k01_freeze/otro_paquete/BUILD.bazel", line 8, column 10, in <toplevel>
		registrar("desde otro paquete")
	File "katas/k01_freeze/kata.bzl", line 9, column 20, in registrar
		REGISTRO.append(nombre)
Error in append: trying to mutate a frozen list value
```

El texto es idéntico en loading y en análisis: no depende del hilo que llama, sino de que el valor pertenece a una evaluación cerrada. El "registro global al que cada macro se apunta" no existe.

Las fronteras, medidas en la kata 02:

| Paso | Qué ocurre |
|---|---|
| Macro muta una lista que recibe del BUILD | funciona: el BUILD sigue vivo |
| BUILD muta la lista **después** de pasarla a una regla | funciona y no llega: el atributo se copió al instanciar |
| Implementación muta una lista **después** de meterla en un provider | llega al consumidor: el provider guarda la referencia |
| Consumidor muta `ctx.attr.x` o `dep[Info].campo` | `trying to mutate a frozen list value` / `frozen dict value` |

Un valor por defecto mutable (`def f(x = [])`) se evalúa una vez y se comparte: tres llamadas en carga devuelven `[0, 1, 2]`, y la cuarta, en análisis, falla por freeze.

### Patrones correctos

**Valor por defecto: `None` y crear dentro.** El valor por defecto se evalúa una vez; lo que se crea en el cuerpo, en cada llamada.

```python
def _acumula_bien(x = None):
    if x == None:
        x = []
    x.append(len(x))
    return x
```

`:default_none`, en análisis: `[0]`, `[0]`, `["propia", 1]`. Cada llamada tiene su lista, y funciona en cualquier fase porque no toca nada congelado.

**Ampliar un valor ajeno: copiar.** `list(REGISTRO)` o `REGISTRO + ["d"]` crean un valor nuevo, que pertenece a quien lo crea (`:copiar`). El original no cambia.

**El registro global: se sustituye por el grafo.** Lo que una macro quería apuntar en una lista compartida, cada target lo publica en un provider, y quien necesita el total lo recoge de sus dependencias con un depset:

```python
RegistroInfo = provider(fields = {"nombres": "depset[str]"})

def _registrado_impl(ctx):
    heredados = [dep[RegistroInfo].nombres for dep in ctx.attr.deps]
    nombres = depset([ctx.label.name], transitive = heredados)
    return [RegistroInfo(nombres = nombres)]
```

`//katas/k02_frontera:registro` depende de `:fases` y `:skyframe`, que dependen las dos de `:intro`. Su salida es `intro`, `fases`, `skyframe`: `intro` llega por dos caminos y aparece una vez. Nadie mutó nada: cada target construyó su valor y lo dejó congelado. Providers y depsets son el módulo 4; aquí importa que el "registro" es una propiedad del grafo, no una variable.

**Provider: termina el valor antes de construirlo.** El provider guarda la referencia, así que la lista se completa primero y se entrega después. Si el dato es una colección de archivos o de strings que se agrega entre targets, va en un depset, que es inmutable desde que nace.

## 2. Terminación (kata 03)

```
Error: function '_factorial' called recursively
```

La detección es **dinámica**: al entrar en una función que ya está en la pila. La recursión mutua cae igual, y también `_aplica(_aplica, 3)`, que nunca se nombra a sí misma. Una función recursiva que nadie llama carga sin error.

```
katas/k03_control/con_while.bzl:3:5: 'while' not supported, use 'for' instead
for loops are not allowed at the top level. ...
if statements are not allowed at the top level. ...
```

El sustituto es un `for` sobre un `range` acotado, con pila explícita si hay que recorrer un árbol. `range` no aloca, pero su tope es de 32 bits con signo: `range(1 << 40)` da `want value in signed 32-bit range`. Mutar lo que se itera es error inmediato: `list value is temporarily immutable due to active for-loop iteration`.

### Patrón correcto: bucle acotado y pila explícita

```python
def _recorrer_arbol(arbol):
    pendientes = [arbol]
    hojas = []
    for _ in range(1000):
        if not pendientes:
            break
        nodo = pendientes.pop()
        if type(nodo) == "list":
            pendientes.extend(reversed(nodo))
        else:
            hojas.append(nodo)
    return hojas
```

Las tres piezas son siempre las mismas: una lista de pendientes que hace de pila, un `for` sobre un `range` que pone el techo, y un `break` cuando la pila se vacía. `reversed` conserva el orden de izquierda a derecha. `:iterativo` devuelve `["a", "b", "c", "d", "e"]` para `["a", ["b", ["c", "d"]], "e"]`.

El techo no es decorativo. Si se agota sin terminar, hay que decirlo: `_collatz` acaba con `fail("limite de iteraciones agotado")` después del bucle, en lugar de devolver un resultado a medias. Para mutar lo que se recorre se itera sobre una copia: `for x in list(xs)` (`:mutar_copia`).

Dos fallos distintos de un `.bzl`: `compilation of module ... failed` (sintaxis, nombres) e `initialization of module ... failed` (compiló y falló al ejecutar el nivel superior).

## 3. Orden determinista (kata 04)

Un dict itera en orden de **primera inserción**. Reasignar una clave no la mueve; borrarla y reinsertarla la manda al final. `update` y `|` siguen la regla: `{"x": 1} | {"a": 2, "x": 3}` es `{"x": 3, "a": 2}`. La igualdad ignora el orden. `popitem()` devuelve el **primero**.

`set` existe en 9.3.1 sin flags. Itera en orden de inserción, así que:

```
a | b   →  set([3, 1, 2, 9])
b | a   →  set([2, 9, 3, 1])
(a | b) == (b | a)  →  True
```

Iguales, y distintos al serializar. Lo que vaya a una línea de comandos se ordena antes, o la clave de acción dependerá de cómo se construyó la colección.

### Patrón correcto: ordenar en la frontera

```
" ".join(a | b)            z a m
" ".join(b | a)            m a z
" ".join(sorted(a | b))    a m z
" ".join(sorted(b | a))    a m z
json.encode(sorted(a | b)) ["a","m","z"]
```

(`:orden_estable`.) Dentro de Starlark el orden de inserción es útil y no hay que pelear con él. Se ordena en el punto donde la colección deja de ser un valor y pasa a ser texto: un argumento, el contenido de un archivo, un JSON. `sorted()` devuelve una lista nueva y no exige que la colección sea mutable. Para quitar duplicados conservando el orden de llegada, las claves de un dict (`:dedup_sin_set`).

Claves: `1` y `True` son distintas; `1` y `1.0` colisionan; una clave repetida en un literal es error (`dictionary expression has duplicate key`); listas, sets y tuplas que contengan listas no son hashables. `hash()` solo acepta strings.

## 4. `struct` y `provider` (kata 05)

```
s1 == s2      True    structs con los mismos campos en otro orden
p1 == p2      True    mismo provider, mismo contenido
p1 == otro    False   providers distintos con campos idénticos
s1 == p1      False
type(p1)      "struct"
str(p1)       struct(secciones = 1, titulo = "a")
```

`type()` y `str()` no distinguen una instancia de provider de un struct; la igualdad sí. Los campos se imprimen en orden alfabético. `json.encode` también ordena las claves, incluidas las de un dict normal: la salida es estable. No codifica depsets ni selects.

`fields` rechaza nombres desconocidos al construir (`got unexpected field 'autor'`) pero **no exige** los declarados: `DocInfo(titulo = "a")` se construye y falla el consumidor con `'DocInfo' value has no field or method 'secciones'`. Para exigir o normalizar hace falta `init`. `to_json()` ya no existe. `struct + struct` funciona si no comparten campos.

### `init`: el constructor de un provider (kata 05, `init.bzl`)

Sin `init`, `provider()` devuelve el provider y su llamada solo acepta campos con nombre, sin exigir ninguno. Con `init`, devuelve una **tupla de dos**: el provider y su constructor crudo.

```python
def _init_doc(*, titulo, secciones = []):
    if type(titulo) != "string" or not titulo:
        fail("titulo debe ser un string no vacio, recibi %r" % (titulo,))
    return {"titulo": titulo, "secciones": depset(secciones)}

DocInfo, _doc_crudo = provider(fields = ["titulo", "secciones"], init = _init_doc)
```

`DocInfo(...)` ya no construye: llama a `_init_doc` con los mismos argumentos, y el dict que devuelve pasa por la validación de `fields`. Eso da cuatro cosas que `fields` solo no da:

| Qué | Cómo | Medido |
|---|---|---|
| Campo obligatorio | parámetro sin valor por defecto | `_init_doc() missing 1 required keyword-only argument: titulo` |
| Valor por defecto | parámetro con valor por defecto | `DocInfo(titulo = "b").secciones.to_list()` es `[]` |
| Normalización | transformar antes de devolver | una lista entra, un `depset` queda guardado |
| Invariante | `fail()` dentro de `init` | `Error in fail: titulo debe ser un string no vacio, recibi ""` |

El error cambia de sitio. Sin `init`, `DocInfo(titulo = "a")` se construía y fallaba el consumidor. Con `init`, falla quien construye, y la traza lleva tres marcos propios: la línea que llamó a `DocInfo(...)`, la línea de `provider(...)` y la de `_init_doc`.

La firma de `init` es la firma del provider:

- `*,` delante obliga a nombrar los argumentos: `DocInfo("a")` da `_init_doc() does not accept positional arguments, but got 1`.
- Sin `*`, se aceptan posicionales: `PosicionalInfo("a", 3)`. Un provider sin `init` nunca los acepta (`DocInfo: unexpected positional arguments`).
- Un argumento que la firma no declara falla en la firma, no en `fields`: `_init_doc() got unexpected keyword argument: autor`.

Lo que `init` devuelve se valida a medias:

```
devuelve una lista           Error: got list for 'return value of provider init()', want dict
dict con un campo de más     Error: got unexpected field 'autor' in call to instantiate provider CampoDeMasInfo
dict con un campo de menos   se construye: struct(titulo = "a"), hasattr(p, "secciones") es False
```

`init` no garantiza que estén todos los campos: lo garantiza su código. Un `init` que olvida una clave reproduce el bug que venía a evitar.

El constructor crudo se salta `init`. `_doc_crudo(titulo = "", secciones = ["sin", "depset"])` construye una instancia con el título vacío y una lista donde debía haber un depset. Solo acepta campos con nombre, rechaza los desconocidos y no exige ninguno: es el `provider()` sin `init`. Por eso se guarda con guion bajo, que impide cargarlo desde otro archivo (sección 7): quien no está en tu `.bzl` solo puede construir por `init`. Dentro, sirve para rutas rápidas que ya tienen los valores normalizados.

La instancia no recuerda por dónde se construyó: una hecha con `init` y otra con el crudo, con los mismos campos, son iguales, y `type()` sigue siendo `"struct"`.

Coste: `init` corre en cada construcción. Un `init` que hace `to_list()` o recorre sus argumentos se paga una vez por target configurado (sección 10).

## 5. Números y strings (kata 06)

Enteros de precisión arbitraria; `//` redondea hacia menos infinito (`-7 // 2` es `-4`); `/` es división real (`7 / 2` es `3.5`). No hay `**`.

Un string no es iterable (`type 'string' is not iterable`); se usa `.elems()`. `len("ñandú")` es `7`: cuenta bytes UTF-8.

`%` y `format` aplican `str()` al valor y `repr()` a lo que haya dentro de una lista: `"%s" % ["x"]` es `["x"]`, con corchetes y comillas. `"%s" % (1, 2)` falla (`not all arguments converted`): la tupla se toma como lista de argumentos. `format` evita eso y a cambio no soporta ancho, conversión ni `{0.campo}`.

`str(Label("//docs:fases"))` es `@@//docs:fases`. Comparar un label con un string escrito a mano da `False`. Y `print("x", label)` muestra `//docs:fases`: lo que ves en un `print` no es lo que obtendrás con `%s`.

### Patrones correctos

```
" ".join([str(x) for x in [1, "x"]])              1 x
etiqueta == Label("//docs:fases")                  True
str(etiqueta) == str(Label("//docs:fases"))        True
etiqueta.package, etiqueta.name                    docs, fases
"//%s:%s" % (etiqueta.package, etiqueta.name)      //docs:fases
```

(`:formato_correcto`.) Una lista no se formatea: se une con `join`, convirtiendo cada elemento. Un label se compara con otro `Label`, no con texto; `Label()` resuelve el string en el contexto del `.bzl` que lo escribe, y la comparación es de objetos. Si hace falta texto, se construye con `.package` y `.name`, que no llevan el prefijo del repositorio. Eso basta para targets del repo principal. Para uno de un repo externo se pierde el repositorio, que está en `.repo_name`: medido el 2026-12-22, `Label("@bazel_tools//tools/bash/runfiles:runfiles")` da `repo_name = "bazel_tools"`, `package = "tools/bash/runfiles"`, `name = "runfiles"`, y un label del repo principal da `repo_name = ""`.

## 6. Ámbito y cierres (kata 07)

Los cierres capturan variables, no valores: `[lambda: i for i in range(3)]` devuelve `[2, 2, 2]`. Se fija con una fábrica o con `lambda k = i: k`.

Una función anidada puede mutar el contenido de una variable exterior y no puede reasignarla: no hay `nonlocal` ni `global`. Cualquier asignación a un nombre lo hace local en toda la función, también si es un global:

```
Error: local variable 'CONTADOR' is referenced before assignment.
```

### Patrón correcto: estado en un contenedor

```python
estado = {"n": 0}
historial = []

def incrementar():
    estado["n"] += 1
    historial.append(estado["n"])
```

`:cierre_mutando_contenedor` devuelve `{"n": 2}` y `[1, 2]`. La función no reasigna `estado`: muta su contenido, y eso sí está permitido. Solo vale dentro de una misma evaluación; un contenedor global ya está congelado cuando lo llama una regla (sección 1). Cuando el estado tiene que salir de la función, se devuelve.

Un global se asigna una sola vez (`'VERSION' redeclared at top level`). `b += [2]` muta en el sitio y los alias lo ven; `c = c + [3]` crea otra lista.

## 7. `load` es un grafo (kata 08)

- Acíclico: `cycle detected in extension files`, con el ciclo dibujado.
- Un símbolo cargado es **local al archivo**. `defs.bzl` hace `load(..., "FORMATOS")` y quien se lo pida recibe `does not contain symbol 'FORMATOS'`. Reexportar es asignar: `load(..., _slug = "slug")` y `slug = _slug`.
- `_privado` no se puede cargar: `symbol '_slug' is private and cannot be imported`. La comprobación es sintáctica y precede a las demás.
- `visibility([...])` dentro del `.bzl` limita qué paquetes pueden cargarlo: `Starlark file ... is not visible for loading from package ...`. Es independiente de la visibilidad de targets.
- Un `.bzl` es un label y necesita paquete: `'...' is not a package; perhaps you meant to put the colon here`.

Patrón de ruleset: `private/` con `visibility` restringida y una fachada que reexporta.

### El patrón, pieza por pieza

```python
# privado/impl.bzl
visibility(["//katas/k08_load/publico"])     # solo la fachada puede cargarlo

def _normalizar(titulo): ...                 # ayudante: guion bajo, no sale del archivo
def slug(titulo): return _normalizar(titulo) # lo que la fachada va a exponer

# publico/defs.bzl
load("//katas/k08_load/privado:impl.bzl", "FORMATOS", _slug = "slug")
slug = _slug                                 # reexportar es asignar
```

`bazel query //katas/k08_load/consumidor:all` devuelve `//katas/k08_load/consumidor:fases_de_bazel`: el consumidor cargó `slug` de la fachada y el nombre del target salió de ahí. Cada barrera protege una cosa distinta: el guion bajo, los ayudantes; `visibility()`, el archivo entero; la reexportación explícita, la lista de lo que es API. Con las tres, todo lo que no está en la fachada se puede renombrar o mover sin romper a nadie, y eso es lo que permite publicar un ruleset con garantías de compatibilidad.

## 8. Qué se evalúa, cuándo y cuántas veces (kata 09)

Tres paquetes cargan `defs.bzl`, que carga `base.bzl`; cada uno llama dos veces a una macro. Servidor limpio:

```
CARGA   base.bzl                    ×1
CARGA   defs.bzl                    ×1
MACRO   doc(...) en //.../pN        ×6
ANALISIS @@//katas/k09_fases/pN:... ×6
```

El nivel superior de un `.bzl` corre una vez, por muchos paquetes que lo carguen, y no vuelve a correr mientras el servidor viva y el archivo no cambie. La macro, una vez por llamada, en loading. La implementación, una vez por configured target, en análisis.

| Cambio | CARGA | MACRO | ANALISIS |
|---|---|---|---|
| Ninguno | 0 | 0 | 0 |
| Comentario en `p1/BUILD.bazel` | 0 | 2 | 2 |
| Comentario en `base.bzl` | 2 | 6 | 6 |
| `--define k=1` | 0 | 0 | 6 |

Un comentario en la hoja del grafo de carga invalida todos los paquetes que la alcanzan y sus targets: la clave es el contenido del archivo. Un cambio de configuración no toca loading.

### Patrón correcto: un archivo por pieza

El radio de un `.bzl` es el conjunto de paquetes que lo alcanzan, y se reduce partiendo archivos. `katas/k09_fases/granular/` tiene dos piezas (`titulo.bzl`, `indice.bzl`), una fachada `todo.bzl` que reexporta las dos, y tres paquetes:

```
bazel query 'rbuildfiles(katas/k09_fases/granular/titulo.bzl)' --universe_scope=//... --order_output=no
//katas/k09_fases/granular/solo_titulo:BUILD.bazel
//katas/k09_fases/granular/por_fachada:BUILD.bazel

bazel query 'rbuildfiles(katas/k09_fases/granular/indice.bzl)' --universe_scope=//... --order_output=no
//katas/k09_fases/granular/solo_indice:BUILD.bazel
//katas/k09_fases/granular/por_fachada:BUILD.bazel
```

`solo_titulo` carga la pieza que usa y no se entera de un cambio en `indice.bzl`. `por_fachada` solo usa `titulo`, pero lo carga de `todo.bzl`, y aparece en las dos listas: quien carga la fachada paga por todo lo que la fachada carga. De ahí salen dos reglas. Dentro del repositorio, cada BUILD carga el archivo concreto que necesita. Y la fachada se reserva para los usuarios de fuera, sabiendo que su comodidad cuesta radio. Las constantes compartidas (`base.bzl` en la kata) van en un archivo propio y pequeño, que cambie poco.

Hallazgo: un `.bzl` cargado desde un BUILD **y** desde una extensión de módulo se evalúa **dos veces** (un `print`, dos líneas). Son contextos de carga separados.

## 9. `select()` es opaco en loading (kata 10)

En loading un `select` no tiene interior. Admite `type`, `str`, `bool`, `==` y `+` con algo del mismo tipo. Todo lo demás falla: `len`, iterar, `in`, `sorted`, `json.encode`, indexar. En análisis `ctx.attr.srcs` ya es una `list`.

```
Error in sorted: in call to sorted(), parameter 'iterable' got value of type 'select', want 'iterable'
```

Es el bug de la macro legacy que manipula `srcs`: funciona hasta que un usuario pasa un `select`. Los tipos de las ramas se validan en loading; las claves, en análisis (`bazel query` lista sin queja un target cuyo `select` apunta a una condición que no existe). `query --output=build` enseña el `select`; `cquery --output=build`, el valor resuelto.

### Patrón correcto: la macro no mira, la regla sí

La macro pasa el valor sin inspeccionarlo, y como mucho lo compone con `+`. La manipulación va en la implementación, donde el `select` ya está resuelto:

```python
def _doc_ordenado_bien_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "srcs = %s\n" % sorted([f.basename for f in ctx.files.srcs]))
```

`//katas/k10_select:ordenado_select_bien` recibe `["intro.md"] + SEGUN_MODO`, el mismo valor que rompía `doc_ordenado`:

```
bazel build //katas/k10_select:ordenado_select_bien           srcs = ["borrador.md", "intro.md"]
bazel build -c opt //katas/k10_select:ordenado_select_bien    srcs = ["final.md", "intro.md"]
```

Una sola definición, ordenada en las dos configuraciones. La regla general: en loading se compone, en análisis se decide.

## 10. Costes ocultos (kata 11)

```
bazel build //katas/k11_costes:todos_n --define k=1 --starlark_cpu_profile=/tmp/n.pprof
python3 tools/pprof_top.py /tmp/n.pprof
```

Con n = 4000 y n = 8000:

```
                         n=4000     n=8000
_depset_tolist  (cum)    360 ms    1520 ms
_dict_copia     (cum)    270 ms     760 ms
concat          (cum)     10 ms      30 ms
```

Con n = 40000, `xs = xs + [i]` cuesta 570 ms; `xs += [i]` y `append`, 10 ms. No son la misma operación. `depset(d.to_list() + [i])` en bucle es el peor patrón medido; `depset(transitive = [...])` con 40000 hijos, 60 ms. `depset + depset` no existe (`unsupported binary operation`). En otra ejecución, lado a lado: `_depset_tolist` 560 ms con 4000 y 1130 ms con 8000; `_depset_transitive` 10 ms en los dos casos, y 20 ms con 40000. El patrón correcto es `depset(directos, transitive = [hijos])` en una sola llamada, y `to_list()` una vez, al final, en quien de verdad necesita la lista. Los tiempos absolutos varían entre ejecuciones: se lee la proporción al doblar `n`. La memoria que retienen estos patrones, y cómo proyectarla sobre un monorepo, es el módulo 14.

El perfil muestrea cada 10 ms de CPU de Starlark. Sale vacío (69 bytes) cuando no corre Starlark: análisis en caché. Con `--nobuild` **sí** produce datos si hay análisis pendiente; el archivo vacío apuntado en un módulo anterior era caché, no el flag. `bazel query` también lo acepta y perfila loading.

## 11. Tipos (kata 12)

9.3.1 acepta anotaciones en `.bzl` sin flags y las **ignora**: `_repetir(3, 2)` con `texto: str` devuelve `6`, y un tipo inexistente ni se resuelve. Con `--experimental_starlark_type_checking`:

```
Error: in call to _contar(), parameter 'palabras' got value of type 'list[int]', want 'list[str]'
Error: _titulo(): returns value of type 'int', declares 'str'
```

Se comprueban parámetros y retorno en cada llamada; la anotación de una variable local, no. Prohibidas en BUILD y en `.scl`. Todo experimental.

## 12. Tooling (kata 13)

- **buildifier** (instalado; también `@buildifier_prebuilt//:buildifier`). Formatea, ordena `load` y listas conocidas, y **deduplica**: un `srcs` con un label repetido, que Bazel rechaza, queda arreglado tras `--mode=fix`. `--lint=warn` detecta sin ejecutar varias trampas de este módulo (`string-iteration`, `uninitialized`, `depset-union`, `overly-nested-depset`). Su aviso `integer-division` contradice a 9.3.1.
- **buildozer** (no instalado; `@buildifier_prebuilt//:buildozer`). Edita el **texto** del BUILD: ve la llamada `doc_set(...)`, no los targets que genera (`rule 'manual_base' not found`). `bazel query --output=build` da `generator_function` y `generator_name` para volver del target a la llamada.
- **stardoc** (BCR, 0.8.1) renderiza lo que extrae la regla nativa `starlark_doc_extract`. La primera vez compila `protoc`.

## 13. Trampas verificadas

- El mismo `def f(x = [])` funciona en carga y falla en análisis.
- `a | b` y `b | a` son iguales y se serializan distinto.
- `DocInfo(titulo = "a")` con `fields = ["titulo", "secciones"]` se construye.
- Pedir un símbolo `_privado` de un `.bzl` no visible da el error de privado, no el de visibilidad.
- Un `select` sin rama aplicable o con condición inexistente supera `bazel query`.

## 14. Conexión con módulos anteriores

- Módulo 4: `to_list()` en cadena era el coste señalado; aquí está medido. El límite de profundidad 3500 reaparece en `depset_cadena_n`. Y `map_each` debía ser función de nivel superior: ahora sabes qué captura un cierre.
- Módulo 9: los `print` de un aspecto reaparecían al cambiar `--define`: es la columna ANALISIS de la tabla.
- Módulo 8: el select resuelto que ve una transición saliente es el paso de loading a análisis de la sección 9.

## 15. Caja forense

| Pregunta | Comando |
|---|---|
| ¿Qué `.bzl` carga este paquete? | `bazel query 'loadfiles(//p:all)'` |
| ¿Qué paquetes recarga tocar este `.bzl`? | `bazel query 'rbuildfiles(ruta/x.bzl)' --universe_scope=//... --order_output=no` |
| ¿Qué macro generó este target? | `bazel query --output=build //p:t` (`generator_function`) |
| ¿`select` sin resolver o resuelto? | `query --output=build` frente a `cquery --output=build` |
| ¿Dónde se va la CPU de Starlark? | `--starlark_cpu_profile=f` con análisis no cacheado, y `tools/pprof_top.py f` |
| ¿Problemas estáticos? | `buildifier --mode=check --lint=warn` |

## 16. Curiosidades de versión

- `set` sin flag (`--experimental_enable_starlark_set` en `true`).
- `--experimental_starlark_type_syntax` en `true`; `--experimental_starlark_type_checking` en `false`.
- `struct.to_json()` no existe; `depset + depset` no existe.
- No verificado: comportamiento en Bazel 7 u 8, y `pprof` de Go sobre el perfil (no instalado; se usó el script del ejercicio).

## 17. Preguntas

1. Un PR a rules_py añade a un `.bzl` público `_SEEN = {}` y una macro `py_thing(name)` que hace `_SEEN[name] = True` para avisar de nombres duplicados entre paquetes. Predice el mensaje exacto y la fase en que falla. Propón un diseño que detecte duplicados dentro de un paquete y explica por qué entre paquetes es imposible desde Starlark.
2. Una regla hace `args.add("--paths=%s" % ctx.attr.paths)` y otra `args.add("--label=%s" % ctx.label)`. Escribe lo que recibe la herramienta en cada caso para `paths = ["a", "b"]` y el target `//docs:fases`. ¿Cuál de las dos rompe el cache hit entre el repo raíz y el mismo código consumido como dependencia externa, y qué habría que mirar en `aquery` para comprobarlo? (La parte de dependencia externa no está verificada en el ejercicio: di cómo la verificarías.)
3. Tu `defs.bzl` raíz, cargado por los 4000 paquetes del monorepo, carga un `constants.bzl`. Alguien corrige una errata en un comentario de `constants.bzl`. Con la tabla de la sección 8, predice qué se reevalúa en loading y en análisis y qué ocurre con las acciones. Rediseña el grafo de carga para acotar el daño y da el comando que mide el radio antes de mergear.
4. Una macro legacy hace `srcs = [s for s in srcs if not s.endswith("_test.py")]`. Un usuario pasa `srcs = select({...})`. Predice el error. Da dos soluciones, una que conserva la macro y otra que mueve el filtrado, y di en qué fase corre cada una y qué puede ver.
5. En un perfil, una implementación que hace `all = all + dep[Info].files.to_list()` por cada dependencia pasa de 200 ms a 800 ms al doblar el número de dependencias. Diagnostica con la kata 11, reescríbela, y explica por qué cambiar a `all += ...` arregla la curva de CPU pero no el problema de fondo del módulo 4.
6. Quieres anotar tipos en la API pública de un ruleset que soporta varias versiones de Bazel y RBE. Con lo observado en la kata 12, enumera qué puede romperse y para quién (usuarios sin el flag, con el flag, en `.scl`, con el flag de sintaxis desactivado), y decide si lo aceptarías hoy en un PR. Indica qué parte de tu respuesta depende de versiones que no has podido probar.
