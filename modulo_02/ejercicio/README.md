# Ejercicio del módulo 2: Starlark en trece katas

Cada kata es un paquete pequeño bajo `katas/`. La regla es siempre la misma: **lee el `.bzl`, escribe tu predicción, y solo entonces ejecuta**. Las respuestas, con la salida real de Bazel 9.3.1, están en `SOLUCIONES.md`. No lo abras antes de predecir.

## Cómo se ejecuta una kata

```
katas/kata.bzl            kata_rule(casos) → regla ejecutable; casos(regla, ok, trampas) → un target por caso
katas/kNN_tema/kata.bzl   funciones Starlark; cada una es un "caso" y devuelve una lista de valores
katas/kNN_tema/BUILD.bazel
```

`kata_rule` evalúa la función del caso **en análisis** y escribe un script que imprime una línea por valor devuelto.

```
bazel run --ui_event_filters=-info --noshow_progress //katas/k04_orden:dict_insercion
```

- Los casos `ok` entran en `bazel build //...`.
- Los casos `trampas` fallan en análisis y llevan `tags = ["manual"]`: hay que pedirlos por nombre. El error es la respuesta.
- Lo que rompe el **paquete entero** (errores de sintaxis, de `load`, de loading) no está cableado: son archivos sueltos que nadie carga, o líneas comentadas al final del `BUILD.bazel` bajo "Tarea". Las añades de una en una, ejecutas `bazel query //katas/kNN_tema:all`, miras el error y las quitas.

`bazel build //...` compila tal cual. Imprime líneas `DEBUG` de las katas 09 y 10: es deliberado.

Grafo de carga de la infraestructura: `kNN/BUILD.bazel → kNN/kata.bzl → //katas:kata.bzl`. Las katas 02, 08, 09, 10, 11 y 13 usan reglas propias en lugar de `kata_rule` porque lo que enseñan no cabe en una función pura.

## Las katas

| Kata | Tema | Qué predecir |
|---|---|---|
| `k01_freeze` | congelación de globales | qué casos mutan `REGISTRO` con éxito, cuáles fallan y con qué mensaje; qué devuelve una función con `x = []` por defecto llamada tres veces en carga |
| `k02_frontera` | BUILD → regla → provider | qué títulos ve `:leer`; cuál de los tres `append` del camino llega al consumidor y cuál no |
| `k03_control` | recursión, `while`, bucles | qué mensaje da cada forma de recursión y **en qué fase**; cuáles de los cuatro `.bzl` sueltos son error de compilación y cuál de ejecución |
| `k04_orden` | dict, set, claves | el orden exacto de cada dict y set impreso; qué devuelve `popitem()`; cuáles de las claves "raras" se aceptan |
| `k05_struct_provider` | struct vs provider | las cuatro igualdades; `type()` de una instancia de provider; el orden de los campos al imprimir y en JSON; qué devuelve `provider(init = ...)`, qué valida `init` y qué se salta el constructor crudo |
| `k06_numeros_strings` | enteros, floats, strings | `-7 // 2`, `-7 % 3`, `7 / 2`; `len("ñandú")`; qué imprime `"%s" % Label(...)` |
| `k07_ambito` | cierres y ámbito | las tres listas de lambdas; qué imprime `alias`; qué caso falla y por qué el mensaje habla de variable **local** |
| `k08_load` | `load` como grafo | cuáles de las siete cargas de la tarea fallan, con qué error, y cuál funciona contra pronóstico |
| `k09_fases` | cuántas veces corre cada `print` | número de líneas `CARGA`, `MACRO` y `ANALISIS` en cada paso de la tarea 9 |
| `k10_select` | `select()` opaco | qué operaciones de la lista de la tarea 10 sobreviven; en qué fase falla cada target `manual` |
| `k11_costes` | costes ocultos | qué modos son cuadráticos; cuánto crece cada uno al doblar `n`; si `xs += [i]` es como `xs = xs + [i]` |
| `k12_tipos` | anotaciones de tipo | cuántos de los cinco casos fallan sin flags y cuántos con `--experimental_starlark_type_checking` |
| `k13_tooling` | buildifier, buildozer, stardoc | qué cambia buildifier en `desordenado/`; qué targets ve buildozer frente a `bazel query` |

## Trampas deliberadas

- `k01_freeze:default_carga` funciona y `k01_freeze:default_analisis` no, llamando a la misma función.
- `k02_frontera`: el `BUILD.bazel` muta `TITULOS` después de instanciar la regla. Mira si llega.
- `k03_control:por_parametro` no se llama a sí misma por nombre.
- `k04_orden:set_algebra`: `a | b` y `b | a` no se imprimen igual. Decide si son iguales.
- `k05_struct_provider:suma` está en la lista `ok`.
- `k06_numeros_strings:formato`: la última línea compara `str(Label("//docs:fases"))` con `"//docs:fases"`.
- `k08_load`: una de las cargas "prohibidas" de la tarea falla por un motivo distinto del que parece.
- `k09_fases`: `comun.bzl` tiene un solo `print` a nivel de módulo. Cuenta cuántas veces sale.
- `k10_select:condicion_inexistente` carga sin problemas con `bazel query`.
- `k11_costes`: `depset_cadena_n` y `depset_suma_n` no terminan, por razones distintas.
- `k12_tipos`: los cinco casos están en `ok`.
- `k13_tooling/desordenado`: buildifier hace algo más que dar formato.

## Tareas

1. **Freeze.** `bazel run //katas/k01_freeze:leer`, luego `:copiar`, `:default_carga`, `:interior`, y las trampas `:mutar` y `:default_analisis`. Después descomenta `registrar(...)` en `katas/k01_freeze/otro_paquete/BUILD.bazel` y ejecuta `bazel query //katas/k01_freeze/otro_paquete:all`. Compara el mensaje con el de `:mutar`. Vuelve a comentarla.
2. **Frontera.** `bazel build //katas/k02_frontera:leer //katas/k02_frontera:copiar && cat bazel-bin/katas/k02_frontera/leer.txt bazel-bin/katas/k02_frontera/copiar.txt`. Luego `bazel build //katas/k02_frontera:mutar_attr`, `:mutar_provider`, `:mutar_dict`.
3. **Control.** `bazel run //katas/k03_control:iterativo` y `:mutar_copia`; luego las seis trampas. Después añade, de una en una, las cuatro cargas listadas al final de `katas/k03_control/BUILD.bazel` y ejecuta `bazel query //katas/k03_control:all` con cada una.
4. **Orden.** Los seis casos `ok` de `k04_orden` y sus siete trampas. Antes de `:dict_fusion`, escribe en papel el dict completo tras cada línea.
5. **Struct y provider.** Los cinco casos `ok` de `k05_struct_provider` y sus nueve trampas. Después la segunda parte, `init.bzl`: predice qué imprime `:que_devuelve`, `:normaliza`, `:crudo_se_salta_init` e `:init_campo_de_menos`, y el mensaje de las ocho trampas (`:campo_obligatorio`, `:validacion`, `:argumento_desconocido`, `:posicional_no_aceptado`, `:init_no_devuelve_dict`, `:init_campo_de_mas`, `:crudo_posicional`, `:crudo_campo_desconocido`). En `:campo_obligatorio`, lee la traza y di qué línea es la del productor.
6. **Números y strings.** Los cuatro casos `ok` de `k06_numeros_strings`, las nueve trampas, y las tres cargas del final del `BUILD.bazel`.
7. **Ámbito.** Los nueve casos `ok` de `k07_ambito`, las tres trampas y la carga de `reasignar_global.bzl`.
8. **Load.** `bazel query //katas/k08_load/consumidor:all --output=build`. Añade las siete cargas del final de `consumidor/BUILD.bazel` de una en una. Luego `bazel query 'loadfiles(//katas/k08_load/consumidor:all)'` y `bazel query 'rbuildfiles(katas/k08_load/privado/impl.bzl)' --universe_scope=//... --order_output=no`.
9. **Fases.** Con `P="//katas/k09_fases/p1:all //katas/k09_fases/p2:all //katas/k09_fases/p3:all"`, y filtrando con `2>&1 | grep -E 'DEBUG|Analyzed'`:
   1. `bazel shutdown && bazel build $P`
   2. `bazel build $P` otra vez
   3. añade un comentario al final de `katas/k09_fases/p1/BUILD.bazel` y `bazel build $P`
   4. añade un comentario al final de `katas/k09_fases/lib/base.bzl` y `bazel build $P`
   5. `bazel build $P --define k=1`
   6. `bazel shutdown && bazel build //katas/k09_fases:desde_ext`, y repite sin `shutdown`, y otra vez con él
   
   Quita los comentarios al terminar.
10. **Select.** `bazel query //katas/k10_select:all`, `bazel build //katas/k10_select:manual && cat bazel-bin/katas/k10_select/manual.txt`, lo mismo con `-c opt`. Compara `bazel query //katas/k10_select:manual --output=build` con `bazel cquery` del mismo target. Construye `:sin_default` y `:condicion_inexistente`. Después añade, de una en una, las once líneas del final del `BUILD.bazel`.
11. **Costes.** `bazel build //katas/k11_costes:todos_n --define k=1 --starlark_cpu_profile=/tmp/n.pprof && python3 tools/pprof_top.py /tmp/n.pprof`. Repite con `:todos_2n` y `--define k=2`. Luego `//katas/k11_costes:lineales_grande //katas/k11_costes:concat_grande //katas/k11_costes:str_concat_grande`. Repite una invocación **sin cambiar** `--define` y mira el perfil. Construye `:depset_cadena_n` y `:depset_suma_n`. Por último `bazel shutdown && bazel query //katas/k11_costes/en_carga:all --starlark_cpu_profile=/tmp/q.pprof` y lee el perfil.
12. **Tipos.** Los cinco casos de `k12_tipos` sin flags y con `--experimental_starlark_type_checking`. Luego las tres líneas del final del `BUILD.bazel`, cada una con y sin el flag. Por último `bazel build //katas/k12_tipos:all --noexperimental_starlark_type_syntax`.
13. **Tooling.**
    1. `buildifier --mode=diff katas/k13_tooling/desordenado/BUILD.bazel katas/k13_tooling/desordenado/defs.bzl` y `buildifier --mode=check --lint=warn` sobre los mismos archivos. Sin buildifier en el PATH: `bazel run @buildifier_prebuilt//:buildifier -- --mode=check --lint=warn -r katas/k13_tooling/desordenado`.
    2. Duplica `":par"` en los `srcs` de `todo`, ejecuta `bazel query //katas/k13_tooling/desordenado:all`, y después `buildifier` en modo fix sobre ese `BUILD.bazel`. Mira qué pasó con el duplicado.
    3. `buildifier --mode=check --lint=warn katas/k06_numeros_strings/kata.bzl katas/k07_ambito/kata.bzl katas/k11_costes/defs.bzl`: cuenta cuántas trampas de las katas anteriores detecta sin ejecutar nada, y cuál de sus avisos contradice lo que viste en la kata 06.
    4. `bazel run @buildifier_prebuilt//:buildozer -- 'print kind name' '//katas/k13_tooling:%doc_library'` frente a `bazel query 'kind(doc_library, //katas/k13_tooling:all)'`.
    5. `bazel run @buildifier_prebuilt//:buildozer -- -stdout 'add deps :base' //katas/k13_tooling:skyframe` (no escribe en disco), y `'print srcs' //katas/k13_tooling:manual_base`.
    6. `bazel build //katas/k13_tooling:extract.textproto && cat bazel-bin/katas/k13_tooling/extract.textproto`. Luego `bazel build //katas/k13_tooling:referencia && cat bazel-bin/katas/k13_tooling/referencia.md`: la primera vez compila `protoc` desde fuentes.

## Herramienta auxiliar

`tools/pprof_top.py` resume un perfil de `--starlark_cpu_profile` (tiempo propio y acumulado por función) usando solo la biblioteca estándar de Python. Si tienes `pprof` o Go instalados, `pprof -top archivo.pprof` da lo mismo con más opciones; en esta máquina no estaban y esa vía queda sin verificar.

## Patrones correctos

Después de cada trampa, su salida. Predice el resultado antes de ejecutar.

- `bazel run //katas/k01_freeze:default_none`: el valor por defecto con `None`.
- `bazel build //katas/k02_frontera:registro && cat bazel-bin/katas/k02_frontera/registro.txt`: el registro global, hecho con providers. ¿Cuántas veces sale `intro`?
- `bazel run //katas/k03_control:iterativo`: recursión sustituida por pila explícita.
- `bazel run //katas/k04_orden:orden_estable`: qué líneas coinciden entre sí.
- `bazel run //katas/k06_numeros_strings:formato_correcto`.
- `bazel run //katas/k07_ambito:cierre_mutando_contenedor`.
- `bazel query //katas/k08_load/consumidor:all`: el patrón de fachada funcionando. Localiza las tres barreras en `privado/impl.bzl` y `publico/defs.bzl`.
- `bazel query 'rbuildfiles(katas/k09_fases/granular/indice.bzl)' --universe_scope=//... --order_output=no`: antes de ejecutar, di si `por_fachada` sale en la lista. Repite con `titulo.bzl` y `todo.bzl`.
- `bazel build //katas/k10_select:ordenado_select_bien`, con y sin `-c opt`, y `cat` de su salida.
- `k11_costes`: compara `_depset_transitive` y `_depset_tolist` en el perfil de `todos_n` y `todos_2n`.
