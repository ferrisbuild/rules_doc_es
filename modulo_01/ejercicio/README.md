# Ejercicio del Módulo 1

Workspace mínimo en Bazel 9.3.1 sin dependencias externas. Dos reglas: `doc_library` (solo providers, sin acciones) y `doc_bundle` (una acción). Un target trampa: `//docs:manual_impuro`.

## Tareas

1. **Observa.** `bazel build //docs:manual` y luego `bazel aquery 'mnemonic("DocConcat", //docs:manual)'`. Identifica inputs, outputs, línea de comandos y `ActionKey`. Anota el `ActionKey`.

2. **Invalida.** Edita `content/03_skyframe.md`. Ejecuta `bazel build //docs:manual --explain=/tmp/e.log --verbose_explanations` y lee el log. Luego edita `content/01_intro.md` (el diamante) y repite. ¿Cuántas acciones corrieron en cada caso y por qué no más?

3. **Rompe la clave.** Cambia `progress_message`, mide el `ActionKey`. Revierte. Cambia `mnemonic`, mide. Revierte. Añade `env = {"FOO": "1"}` a la acción, mide. Documenta qué entra en la clave y qué no.

4. **Impureza.** Construye `//docs:manual_impuro` tres veces, con `bazel clean` entre la segunda y la tercera. Explica el resultado con la lección. Luego ejecuta la tercera con `--disk_cache=` (vacío) y observa la diferencia.

5. **Orden de depset.** Cambia `order = "postorder"` por `"preorder"` solo en `doc_bundle`. Construye. Lee el error o la salida y explica por qué Bazel se comporta así.

6. **Flatten prohibido.** Reescribe `_doc_library_impl` para que `DocInfo.transitive_docs` sea una lista construida con `to_list()` de cada dep y luego concatenada. Funciona. Ahora razona: con una cadena de N librerías, ¿cuántos elementos se copian en total durante el análisis? Ese número es la razón por la que el módulo 4 existe.

7. **Fase incorrecta.** Intenta leer el contenido de `ctx.files.srcs[0]` dentro de `_doc_library_impl`. Anota el error exacto que da Bazel y explica en qué fase estás y por qué no es posible.
8. **Un target, dos configured targets.** Ejecuta `bazel query //docs:manual`, `bazel cquery //docs:manual` y `bazel cquery //docs:manual -c opt`. Anota qué imprime cada uno y por qué `query` no muestra un hash. Añade `--output=files` a los dos `cquery` y compara las rutas. Luego construye con `-c opt`: ¿se ejecuta `DocConcat` otra vez? ¿Qué aviso da Bazel al cambiar de `-c` y qué le pasa al analysis cache?

## Estructura

```
MODULE.bazel          módulo bzlmod sin dependencias
.bazelrc              strict_action_env, sin red en el sandbox
tools/concat.sh       el "compilador" (archivo fuente ejecutable, no sh_binary)
tools/concat_impuro.sh  el compilador no determinista
docs/defs.bzl         DocInfo, doc_library, doc_bundle
docs/BUILD.bazel      base ◀── fases ◀── manual
                      base ◀── skyframe ◀── manual
content/*.md          fuentes
```
