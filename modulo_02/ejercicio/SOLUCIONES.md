# Soluciones de las katas del módulo 2

Todas las salidas son de Bazel 9.3.1 en esta máquina (macOS arm64). Las rutas absolutas se han recortado a relativas al workspace. Si tu salida difiere, gana tu salida: apúntalo.

## Kata 01: freeze

```
:leer            ["a", "b", "c"]
:copiar          ["a", "b", "c", "d"]
                 ["a", "b", "c"]
:default_carga   [0, 1, 2]
                 ["propia", 1]
:interior        struct(items = [1, 2])
                 (1, [2, 3])
:mutar           Error in append: trying to mutate a frozen list value
:default_analisis Error in append: trying to mutate a frozen list value
```

- `REGISTRO.append("b")` y `registrar("c")` ocurren **mientras `kata.bzl` se está evaluando**: el módulo es dueño de sus valores y puede mutarlos. Cuando termina la última sentencia del archivo, todo lo alcanzable desde sus globales se congela, de forma transitiva y para siempre.
- `:mutar` llama a `registrar` desde el hilo de análisis de un target. El hilo no importa: lo que importa es que el valor ya está congelado. Con la línea descomentada en `otro_paquete/BUILD.bazel` el error es **el mismo texto**, esta vez en loading y tumbando el paquete:

```
ERROR: Traceback (most recent call last):
	File "katas/k01_freeze/otro_paquete/BUILD.bazel", line 8, column 10, in <toplevel>
		registrar("desde otro paquete")
	File "katas/k01_freeze/kata.bzl", line 9, column 20, in registrar
		REGISTRO.append(nombre)
Error in append: trying to mutate a frozen list value
ERROR: package contains errors: katas/k01_freeze/otro_paquete: ...
```

- En ese mismo `BUILD.bazel`, `LOCAL.append(...)` funciona: la lista pertenece al hilo que evalúa ese BUILD y sigue viva hasta que el BUILD termina.
- El valor por defecto `x = []` se evalúa **una vez**, al ejecutar el `def`. Las tres llamadas en carga comparten la lista (`[0, 1, 2]`, la trampa clásica de Python). Después la lista se congela con el módulo, y la cuarta llamada, en análisis, falla. Pasando una lista propia (`["propia"]`) no hay problema.
- `struct` y `tuple` son inmutables en superficie: sus contenidos mutables siguen siéndolo hasta que alguien los congela.

Consecuencia de diseño: el patrón "registro global al que cada macro se apunta" no existe en Starlark. Lo que cruza de un módulo a otro es de solo lectura.

### Patrón correcto

```
:default_none   [0]
                [0]
                ["propia", 1]
```

`x = None` y crear la lista dentro: cada llamada tiene la suya, en cualquier fase.

## Kata 02: frontera

```
leer.txt     intro / fases / anadido por la macro / anadido despues de crear el provider
copiar.txt   los cuatro anteriores / apendice / z
:mutar_attr      Error in append: trying to mutate a frozen list value
:mutar_provider  Error in append: trying to mutate a frozen list value
:mutar_dict      Error: trying to mutate a frozen dict value
```

Tres `append` en el camino:

1. `con_extra(TITULOS)` muta la lista del BUILD desde una función de un `.bzl`. Funciona: la lista es del hilo del BUILD, que sigue en marcha. Una macro puede mutar los argumentos que recibe. Que deba hacerlo es otra cuestión.
2. `TITULOS.append(...)` **después** de instanciar `doc_titulos`. Funciona, pero no llega: al instanciar la regla, Bazel convierte y copia el valor del atributo. El target guarda una foto.
3. `titulos.append(...)` dentro de la implementación, **después** de construir `TitulosInfo`. Llega al consumidor: el provider guarda una referencia a la lista, no una copia, y la lista sigue mutable hasta que la implementación retorna. En ese momento se congela todo lo que devuelve.

El consumidor recibe `ctx.attr.extra` y `dep[TitulosInfo]` congelados. `info.titulos + ctx.attr.extra` crea una lista nueva y mutable: copiar es la única forma de "modificar" lo recibido.

### Patrón correcto: el registro es el grafo

```
bazel build //katas/k02_frontera:registro && cat bazel-bin/katas/k02_frontera/registro.txt
intro
fases
skyframe
```

Cada `registrado` publica su nombre en `RegistroInfo` junto con los de sus `deps`; `listar_registro` une los depsets. `intro` llega por `:fases` y por `:skyframe` y sale una vez.

## Kata 03: control

```
:iterativo            15511210043330985984000000
                      ["a", "b", "c", "d", "e"]
                      111
:mutar_copia          [1, 2, 3, 1, 2, 3]
                      {"a": 1, "ax": 1}
:directa              Error: function '_factorial' called recursively
:mutua                Error: function '_par' called recursively
:por_parametro        Error: function '_aplica' called recursively
:rango_enorme         Error in range: got 1099511627776 for stop, want value in signed 32-bit range
:mutar_iterando       Error in append: list value is temporarily immutable due to active for-loop iteration
:mutar_dict_iterando  Error: dict value is temporarily immutable due to active for-loop iteration
```

- La recursión se detecta **en ejecución**, al entrar en una función que ya está en la pila. No es un análisis estático: `_aplica(_aplica, 3)` nunca se nombra a sí misma y cae igual. Un `.bzl` con una función recursiva que nadie llama carga sin problemas. Con una lambda el mensaje es `function 'lambda' called recursively`.
- El sustituto es un `for` sobre un `range` acotado con pila explícita. `range` es perezoso (no aloca), pero su tope es un entero de 32 bits con signo: `range(1 << 40)` falla; `range((1 << 31) - 1)` vale.
- Mutar una lista o dict mientras se itera es un error inmediato, no un comportamiento indefinido. `list(xs)` y `d.keys()` devuelven copias.

Las cuatro cargas:

```
con_while.bzl          'while' not supported, use 'for' instead
                       → compilation of module '.../con_while.bzl' failed
for_global.bzl         for loops are not allowed at the top level. You may move it inside a function or use a comprehension, [f(x) for x in sequence]
if_global.bzl          'MODO' redeclared at top level
                       if statements are not allowed at the top level. You may move it inside a function or use an if expression (x if condition else y).
recursion_en_carga.bzl Error: function '_bajar' called recursively
                       → initialization of module '.../recursion_en_carga.bzl' failed
```

Las tres primeras son errores de **compilación** del módulo (el archivo no llega a ejecutarse); la cuarta es de **inicialización** (compila, falla al evaluar el nivel superior). Las dos palabras aparecen en el mensaje y distinguen el tipo de fallo.

## Kata 04: orden

```
:dict_insercion  {"z": 9, "m": 3, "a": 4}
                 ["z", "m", "a"]
                 ["a", "m", "z"]
                 True
:dict_fusion     {"b": 9, "a": 2, "c": 3, "0": 0}
                 {"x": 3, "a": 2}
                 ("b", 9)
                 {"0": 0, "a": 2, "b": 9, "c": 3}
:set_basico      set
                 set(["z", "a", "m", "b"])
                 ["z", "a", "m", "b"]
                 ["a", "b", "m", "z"]
                 True
                 True
:set_algebra     set([3, 1, 2, 9])
                 set([2, 9, 3, 1])
                 set([2])
                 set([3, 1])
                 set([3, 1, 9])
                 True
:dedup_sin_set   ["z", "a", "m"]
:claves_validas  {1: "int", "1": "str", (1, 2): "tupla", True: "bool", None: "none"}
                 5
```

- Dict: orden de **primera inserción**. Reasignar una clave existente conserva su posición (`z` sigue primera). Borrar y reinsertar la manda al final (`a`). La igualdad ignora el orden.
- `update` y `|` siguen la misma regla: las claves que ya estaban mantienen sitio, las nuevas van detrás. `{"x": 1} | {"a": 2, "x": 3}` es `{"x": 3, "a": 2}`.
- `popitem()` devuelve el **primer** elemento, no el último como en Python.
- `set` existe en 9.3.1 sin flags (`--experimental_enable_starlark_set` está en `true` por defecto). Itera en orden de inserción. `a | b` y `b | a` son iguales y se imprimen distinto: si serializas un set a un archivo o a una línea de comandos, el orden depende de cómo lo construiste. Ordena antes de emitir.
- `1` y `True` son claves distintas (en Python colisionan). `1` y `1.0` colisionan.

Trampas:

```
:clave_float            Error: dictionary expression has duplicate key: 1.0
:clave_repetida         Error: dictionary expression has duplicate key: "a"
:clave_lista            Error: unhashable type: 'list'
:clave_set              Error: unhashable type: 'set'
:clave_tupla_con_lista  Error: unhashable type: 'list'
:ordenar_mixto          Error in sorted: unsupported comparison: string <=> int
:hash_de_int            Error in hash: in call to hash(), parameter 'value' got value of type 'int', want 'string'
```

Una clave repetida en un literal es un error, no un "gana la última". Una tupla solo es hashable si todo su contenido lo es. `hash()` solo acepta strings.

### Patrón correcto

```
:orden_estable   z a m
                 m a z
                 a m z
                 a m z
                 ["a","m","z"]
```

Se ordena al convertir a texto, no antes.

## Kata 05: struct y provider

```
:igualdad   True    s1 == s2: mismo contenido, distinto orden de campos
            True    p1 == p2: mismo provider, mismo contenido
            False   p1 == otro: providers distintos con los mismos campos
            False   s1 == p1: struct contra instancia de provider
:identidad  struct
            struct                              ← type() de una instancia de provider
            Provider
            struct(secciones = 1, titulo = "a") ← campos en orden alfabético, no de declaración
            <provider>
            ["secciones", "titulo"]
            struct(cosa = 2, cualquier = 1)     ← provider() sin fields acepta cualquier campo
            struct(secciones = 0, titulo = "MINUSCULAS")
:json       {"anidado":{"k":null},"mapa":{"x":1.5},"secciones":[1],"titulo":"a"}
            {"secciones":[1,2],"titulo":"a"}
            {"anidado": {"k": None}, "mapa": {"x": 1.5}, "secciones": [1], "titulo": "a"}
            dict
            { "a": [ true ], "b": 1 }   (indentado con tabuladores)
:como_clave {struct(a = 1, b = (2,)): "struct", struct(secciones = 0, titulo = "a"): "provider", <provider>: "el provider mismo"}
:suma       struct(a = 1, b = 2)
```

- `type()` no distingue una instancia de provider de un struct, y `str()` tampoco. La igualdad sí: lleva la identidad del provider. Dos providers con campos idénticos son tipos distintos. Para saber de qué provider es algo se pregunta al target (`Info in dep`), no al valor.
- `json.encode` ordena las claves, también las de un dict normal (`{"b": 1, "a": [True]}` sale con `a` primero). La salida es determinista sin esfuerzo. `json.decode` de un objeto devuelve un `dict`, no un struct.
- `struct + struct` funciona si no comparten campos.
- Un struct es hashable solo si todos sus campos lo son.

Trampas:

```
:clave_mutable       Error: unhashable type: 'struct'
:asignar_campo       Error: struct value does not support field assignment
:campo_no_declarado  Error: got unexpected field 'autor' in call to instantiate provider DocInfo
:campo_omitido       Error: 'DocInfo' value has no field or method 'secciones'
                     Available attributes: titulo
:to_json             Error: 'struct' value has no field or method 'to_json'
:json_de_depset      Error in encode: in struct field .archivos: cannot encode depset as JSON
:comparar            Error: unsupported comparison: struct <=> struct
:suma_solapada       Error: cannot add struct instances with common field 'a'
:init_posicional     Error: DocInfo: unexpected positional arguments
```

`fields` valida los nombres al construir, pero **no obliga a darlos todos**: `DocInfo(titulo = "a")` se construye, y el fallo llega en el consumidor que lee `.secciones`. Para exigir campos hace falta `init`. `to_json()` y `to_proto()` ya no existen como métodos; `json.encode` es el camino.

### Segunda parte: `init` (`init.bzl`)

```
:que_devuelve          Provider                 type() de un provider sin init
                       tuple                    type() de lo que devuelve provider(init = ...)
                       2
                       Provider
                       RawConstructor
                       <unknown object com.google.devtools.build.lib.packages.StarlarkProvider$RawConstructor>
:normaliza             depset
                       ["x", "y"]
                       []                       el valor por defecto de la firma
                       struct(secciones = depset(["x", "y"]), titulo = "a")
:posicional            struct(secciones = 0, titulo = "MINUSCULAS")
                       struct(secciones = 3, titulo = "A")
                       struct(secciones = 0, titulo = "K")
:crudo_se_salta_init   struct(secciones = ["sin", "depset"], titulo = "")
                       list
                       True                     crudo == construido por init, mismos campos
                       struct(titulo = "solo titulo")
:misma_identidad       True
                       <provider>
                       struct
:init_campo_de_menos   struct(titulo = "a")
                       False
```

Trampas:

```
:campo_obligatorio        Error: _init_doc() missing 1 required keyword-only argument: titulo
:validacion               Error in fail: titulo debe ser un string no vacio, recibi ""
:argumento_desconocido    Error: _init_doc() got unexpected keyword argument: autor
:posicional_no_aceptado   Error: _init_doc() does not accept positional arguments, but got 1
:init_no_devuelve_dict    Error: got list for 'return value of provider init()', want dict
:init_campo_de_mas        Error: got unexpected field 'autor' in call to instantiate provider CampoDeMasInfo
:crudo_posicional         Error: <raw constructor for DocInfo>: unexpected positional arguments
:crudo_campo_desconocido  Error: got unexpected field 'autor' in call to instantiate provider DocInfo
```

- Con `init`, la firma de la función es el contrato: obligatorios, valores por defecto y si se admiten posicionales. `fields` sigue validando los nombres del dict devuelto, pero no que estén todos (`:init_campo_de_menos`).
- La traza de un fallo en `init` incluye la línea del productor que llamó al provider. Compárala con `:campo_omitido`, donde la traza señala al consumidor.
- El constructor crudo no pasa por `init`: ni valida ni normaliza. Guardarlo con guion bajo es lo que hace que el `init` sea obligatorio para el resto del mundo.

## Kata 06: números y strings

```
:enteros   1267650600228229401496703205376
           100000000000000000000000000000000000000
           246913578024691357802469135780
           int
           3      7 // 2
           -4     -7 // 2   (redondea hacia menos infinito)
           2      -7 % 3    (signo del divisor)
           3.5    7 / 2     (división real)
           float
           255
           -3     int(-3.9) trunca hacia cero
           True   2 == 2.0
           0.30000000000000004
:potencia  1024
:strings   ["a", "b", "c"]
           7                      ← len("ñandú"): bytes UTF-8, no caracteres
           cba
           True
           ababab
           ["a", "b", "", "c"]
           ("//pkg", ":", "nombre")
           core
:formato   a y [1, "x"]
           a y [1, "x"]
           "a" 3 ff None
           2-1-z
           [1, 2]
           50%
           @@//docs:fases
           @@//docs:fases
           Label("//docs:fases")
           False
```

- Enteros de precisión arbitraria. Hay `float`. `/` es división real y devuelve float.
- `%s` y `{}` usan `str()` para un string suelto, pero `repr()` para los elementos **dentro** de una lista: de ahí las comillas en `[1, "x"]`. Formatear una lista en una línea de comandos mete corchetes y comillas.
- `str(Label("//docs:fases"))` es `@@//docs:fases`, con el repo canónico. Comparar labels como strings contra un literal escrito a mano falla. Se comparan `Label` con `Label`, o se usa `.package` y `.name`.
- `print("x", etiqueta)` imprime `//docs:fases` y `print("%s" % etiqueta)` imprime `@@//docs:fases`: `print` no usa `str()` para sus argumentos.

Trampas:

```
:iterar_string         Error: type 'string' is not iterable
:porcentaje_con_tupla  Error: not all arguments converted during string formatting
:formato_con_ancho     Error in format: Missing argument ':>5'
:formato_con_atributo  Error in format: Invalid character '.' inside replacement field
:sumar_string_e_int    Error: unsupported binary operation: string + int
:d_con_string          Error: got string for '%d' format, want int or float
:dividir_por_cero      Error: integer division by zero
:bool_mas_int          Error: unsupported binary operation: bool + int
:comparar_tipos        Error: unsupported comparison: int <=> string
```

`"%s" % (1, 2)` falla porque la tupla se interpreta como lista de argumentos: es el bug clásico de `"%s" % valor` cuando `valor` resulta ser una tupla. `format` no tiene ese problema, y a cambio no soporta ancho, conversión ni acceso a atributos.

Cargas:

```
operador_potencia.bzl        syntax error at '**': expected newline
fstring.bzl                  syntax error at '"hola {NOMBRE}"': expected newline  /  name 'f' is not defined
concatenacion_implicita.bzl  Implicit string concatenation is forbidden, use the + operator
```

### Patrón correcto

```
:formato_correcto   1 x
                    True
                    True
                    docs
                    fases
                    //docs:fases
```

`join` para listas; `Label` contra `Label`; `.package` y `.name` para construir texto.

## Kata 07: ámbito

```
:lambdas_en_comprension     [2, 2, 2]
:lambdas_en_bucle           [2, 2, 2]
:lambdas_con_captura        [0, 1, 2]
                            [0, 1, 2]
:cierre_mutando_contenedor  {"n": 2}
                            [1, 2]
:sombra_de_global           5
                            0
:variable_de_comprension    fuera
                            [0, 1, 2]
:variable_de_for            2
:alias                      [1, 2]
                            [1, 2]
                            [1, 2, 3]
:funciones_como_valores     function
                            function
                            builtin_function_or_method
                            <function nombrada from //katas/k07_ambito:kata.bzl>
                            True
                            False
```

- Los cierres capturan la **variable**, no su valor. Las tres lambdas ven el `i` final. Se fija el valor con una fábrica o con un parámetro por defecto.
- Una función anidada puede leer y **mutar el contenido** de una variable del ámbito exterior. No puede reasignarla: no hay `nonlocal` ni `global`. El contador se guarda en un dict o una lista.
- Cualquier asignación dentro de una función crea una local para **toda** la función. Por eso las tres trampas dan el mismo mensaje, que habla de variable local aunque el nombre sea un global:

```
:cierre_reasignando           Error: local variable 'n' is referenced before assignment.
:leer_global_y_luego_asignar  Error: local variable 'CONTADOR' is referenced before assignment.
:aumentar_global              Error: local variable 'ETIQUETAS' is referenced before assignment.
```

- La variable de una comprensión no escapa; la de un `for` sí.
- `b += [2]` muta la lista en el sitio (y `a` lo ve); `c = c + [3]` crea una lista nueva. Esa diferencia es la kata 11.
- `reasignar_global.bzl`: `'VERSION' redeclared at top level`. Un global se asigna una vez.

## Kata 08: load

`bazel query //katas/k08_load/consumidor:all --output=build` muestra `name = "fases_de_bazel"` y `tags = ["md", "txt"]`: `slug` llega reexportado y `FORMATOS` llega a través de una función.

| Carga | Resultado |
|---|---|
| `publico:defs.bzl`, `"FORMATOS"` | `file '//katas/k08_load/publico:defs.bzl' does not contain symbol 'FORMATOS'` |
| `publico:defs.bzl`, `"_slug"` | `symbol '_slug' is private and cannot be imported` |
| `privado:impl.bzl`, `"slug"` | `Starlark file //katas/k08_load/privado:impl.bzl is not visible for loading from package //katas/k08_load/consumidor. Check the file's 'visibility()' declaration.` |
| `privado:impl.bzl`, `"_normalizar"` | `symbol '_normalizar' is private and cannot be imported` |
| `ciclo:a.bzl`, `"A"` | `cycle detected in extension files:` con el dibujo `a.bzl → b.bzl → a.bzl` |
| `sin_paquete:suelto.bzl` | `Label '//katas/k08_load/sin_paquete:suelto.bzl' is invalid because 'katas/k08_load/sin_paquete' is not a package; perhaps you meant to put the colon here: '//katas/k08_load:sin_paquete/suelto.bzl'?` |
| `//katas/k08_load:sin_paquete/suelto.bzl` | funciona |

- Un símbolo cargado con `load` es **local al archivo**: no se reexporta solo. `defs.bzl` carga `FORMATOS` y aun así "no lo contiene". Reexportar es asignar a un global: `slug = _slug`.
- La cuarta carga falla por el guion bajo, no por la visibilidad: la comprobación de nombre privado es sintáctica y llega antes. Es la trampa anunciada.
- `visibility()` en un `.bzl` controla **quién puede cargarlo**, por paquete. No tiene que ver con `visibility` de targets. `--nocheck_bzl_visibility` lo degrada a aviso.
- Un `.bzl` es un label: necesita vivir en un paquete. No hace falta que el BUILD lo mencione; basta con que exista.
- `loadfiles(...)` lista los `.bzl` transitivos de un paquete; `rbuildfiles(...)` responde "qué paquetes se recargan si toco este `.bzl`".

### El patrón completo

```
bazel query //katas/k08_load/consumidor:all
//katas/k08_load/consumidor:fases_de_bazel
```

Sin tocar nada, el consumidor ya usa el patrón: carga `slug` de la fachada, que lo reexporta desde un archivo con `visibility()` restringida y ayudantes con guion bajo.

## Kata 09: fases

Paso 1, servidor limpio (el orden entre paquetes cambia de una ejecución a otra):

```
CARGA   base.bzl                         ×1
CARGA   defs.bzl (EXTENSION = .md)       ×1
MACRO   doc(intro|fases) en //.../pN     ×6   (2 por paquete)
ANALISIS @@//katas/k09_fases/pN:...      ×6
INFO: Analyzed 9 targets (7 packages loaded, 15 targets configured).
```

Tres paquetes cargan `defs.bzl` y `base.bzl` (este último por dos caminos cada uno). Cada módulo se evalúa **una vez**: el resultado es un nodo de Skyframe compartido. La macro corre una vez por llamada; la implementación, una vez por configured target.

| Paso | CARGA | MACRO | ANALISIS |
|---|---|---|---|
| 2. Repetir | 0 | 0 | 0 |
| 3. Comentario en `p1/BUILD.bazel` | 0 | 2 (solo p1) | 2 (solo p1) |
| 4. Comentario en `lib/base.bzl` | 2 (base y defs) | 6 | 6 |
| 5. `--define k=1` | 0 | 0 | 6 |

- Paso 3: el paquete se reevalúa entero y sus targets se reanalizan, aunque el cambio sea un comentario.
- Paso 4: un comentario en la hoja del grafo de carga invalida todo lo que la carga, transitivamente, y todos los targets de esas reglas. La clave es el contenido del archivo, no su significado. Un `.bzl` "común" cargado por todo el monorepo es un botón de invalidación global.
- Paso 5: `discarding analysis cache`. Loading no depende de la configuración; análisis sí.

Paso 6, extensión:

```
shutdown + build   CARGA comun.bzl ×2, EXT fases_ext ×1, REPO generado ×1
build              (nada)
shutdown + build   CARGA comun.bzl ×2, EXT ×0, REPO ×0
```

`comun.bzl` se evalúa **dos veces** con un solo `print`: una para el `BUILD.bazel` que lo carga y otra para la extensión de módulo. Son contextos de carga distintos y no comparten nodo. Quitando el `load` del BUILD sale una vez. Tras reiniciar el servidor, la extensión y el repo no se reevalúan, pero los `.bzl` se vuelven a cargar. La causa probable es que el resultado de la extensión está en `MODULE.bazel.lock` y el repo ya materializado en el output base; no lo he aislado, queda como no verificado.

### Patrón correcto: radio pequeño

```
rbuildfiles(katas/k09_fases/granular/titulo.bzl)   solo_titulo, por_fachada
rbuildfiles(katas/k09_fases/granular/indice.bzl)   solo_indice, por_fachada
rbuildfiles(katas/k09_fases/granular/todo.bzl)     por_fachada
```

`por_fachada` solo usa `titulo`, y aun así se recarga cuando cambia `indice.bzl`: lo arrastra la fachada.

## Kata 10: select

`bazel query`:

```
type   : select
str    : select({":es_opt": ["final.md"], "//conditions:default": ["borrador.md"]})
bool   : True
dir    : []
suma   : select ["intro.md"] + select({...}) + ["intro.md"]
iguales: True False
```

`manual.txt`:

```
fastbuild                         -c opt
type(ctx.attr.srcs) = list        type(ctx.attr.srcs) = list
srcs = ["intro.md", "borrador.md"] srcs = ["intro.md", "final.md"]
etiqueta = dev                    etiqueta = release
```

`query --output=build` muestra el `select` sin resolver; `cquery --output=build` muestra el valor resuelto para esa configuración.

En loading un `select` solo admite: `type`, `str`/`repr`, `bool` (da `True`), `==`, y `+` (o `|` si las ramas son dicts) con un valor del mismo tipo. Nada que mire dentro.

| Línea añadida | Error |
|---|---|
| `len(SEGUN_MODO)` | `Error in len: in call to len(), parameter 'x' got value of type 'select', want 'iterable or string'` |
| comprensión | `Error: type 'select' is not iterable` |
| `in` | `Error: unsupported binary operation: string in select` |
| `+ "intro.md"` | `Error: Cannot combine incompatible types (select of list, string)` |
| `json.encode` | `Error in encode: cannot encode select as JSON` |
| `select({})` | `Error in select: select({}) with an empty dictionary can never resolve because it includes no conditions to match` |
| `doc_ordenado(srcs = SEGUN_MODO)` | `Error in sorted: in call to sorted(), parameter 'iterable' got value of type 'select', want 'iterable'` |
| `name = SEGUN_MODO` | `Error in doc_modo: doc_modo 'name' attribute must be a string` |
| `visibility = select(...)` | `attribute "visibility" is not configurable` |
| select anidado | `expected value of type 'list(label)' for each branch in select expression of attribute 'srcs' of 'doc_modo' (including '//katas/k10_select:es_opt'), but got select({"//conditions:default": []}) (select)` |
| tipo de rama incorrecto | `expected value of type 'string' for each branch in select expression of attribute 'etiqueta' of 'doc_modo' (including '//katas/k10_select:es_opt'), but got ["lista"] (list)` |

Los tipos de las ramas se validan en **loading**. Las claves se validan en **análisis**:

```
:sin_default            configurable attribute "srcs" in //katas/k10_select:sin_default doesn't match this configuration. Would a default condition help?
:condicion_inexistente  //katas/k10_select:no_existe is not a valid select() condition for //katas/k10_select:condicion_inexistente.
```

Ambos targets aparecen en `bazel query` sin queja. `doc_ordenado` es el bug típico de macro legacy: funciona hasta el día en que un usuario pasa un `select`.

### Patrón correcto

```
bazel build //katas/k10_select:ordenado_select_bien && cat bazel-bin/katas/k10_select/ordenado_select_bien.txt
srcs = ["borrador.md", "intro.md"]
bazel build -c opt //katas/k10_select:ordenado_select_bien && cat bazel-bin/katas/k10_select/ordenado_select_bien.txt
srcs = ["final.md", "intro.md"]
```

`doc_ordenado_bien` ordena en su implementación, con el `select` ya resuelto.

## Kata 11: costes

Perfil de `:todos_n` (n = 4000) y `:todos_2n` (n = 8000), segunda ejecución de cada uno:

```
n = 4000                                   n = 8000
total: 640.0 ms                            total: 2330.0 ms
   self ms     cum ms  funcion                self ms     cum ms  funcion
       0.0      360.0  _depset_tolist           30.0     1520.0  _depset_tolist
     310.0      310.0  depset (<builtin>)     1370.0     1370.0  depset (<builtin>)
      40.0      270.0  _dict_copia              10.0      760.0  _dict_copia
     230.0      230.0  dict (<builtin>)        750.0      750.0  dict (<builtin>)
      50.0       50.0  to_list (<builtin>)     120.0      120.0  to_list (<builtin>)
      10.0       10.0  concat                   30.0       30.0  concat
```

Al doblar `n`: `_depset_tolist` ×4,2; `_dict_copia` ×2,8; `concat` pasa de 10 a 30 ms, con una resolución de 10 ms que no permite afinar más. Los modos lineales no llegan a una muestra de 10 ms. Con n = 40000:

```
     570.0      570.0  concat (defs.bzl)
     130.0      130.0  _str_concat (defs.bzl)
      60.0       60.0  depset (<builtin>)      ← _depset_transitive
      10.0       10.0  _append (defs.bzl)
      10.0       10.0  _aumentada (defs.bzl)
```

- `xs = xs + [i]` copia la lista entera en cada vuelta: cuadrático. `xs += [i]` **muta en el sitio**: lineal, igual que `append`. No son equivalentes ni en coste ni en semántica (kata 07, `alias`).
- `depset(d.to_list() + [i])` en bucle es el peor patrón de la tabla, con diferencia: aplana, copia y vuelve a deduplicar en cada vuelta. Es el `to_list()` en cadena del módulo 4, medido.
- `depset(transitive = [...])` con 40000 hijos: 60 ms.
- Los tiempos absolutos varían mucho entre ejecuciones (la JVM calienta). Lo que se lee es la **proporción** al doblar `n`.

Cuándo el perfil sale vacío: el muestreo es cada 10 ms de CPU de Starlark. Si no cambias nada entre dos invocaciones, análisis está en caché, no corre Starlark y el archivo solo tiene cabecera (69 bytes). `--nobuild` **sí** produce datos si hay análisis que hacer. `bazel query --starlark_cpu_profile` también funciona y captura loading: en `en_carga`, tras `shutdown`, aparece el propio `BUILD.bazel` como frame con `concat` debajo (80 ms), junto a la evaluación de `MODULE.bazel`.

```
:depset_cadena_n  Error in depset: depset depth 3501 exceeds limit (3500)
:depset_suma_n    Error: unsupported binary operation: depset + depset
```

## Kata 12: tipos

| Caso | Sin flags | Con `--experimental_starlark_type_checking` |
|---|---|---|
| `:correcto` | `abab` / `2` | igual |
| `:argumento_malo` | `6` | `Error: in call to _repetir(), parameter 'texto' got value of type 'int', want 'str'` |
| `:elemento_malo` | `3` | `Error: in call to _contar(), parameter 'palabras' got value of type 'list[int]', want 'list[str]'` |
| `:retorno_malo` | `7` | `Error: _titulo(): returns value of type 'int', declares 'str'` |
| `:local_mal_anotada` | `7` | `7` |

- 9.3.1 **acepta la sintaxis** de anotaciones en `.bzl` sin flags (`--experimental_starlark_type_syntax` vale `true` por defecto) y **las ignora**: cero fallos de cinco.
- Con el flag de comprobación se validan parámetros y retorno en cada llamada, incluidos los tipos de los elementos. La anotación de una variable local no se comprueba: tres fallos de cinco.
- `tipo_inexistente.bzl`: sin el flag carga sin error (los nombres de tipo ni se resuelven); con él, `name 'NoExiste' is not defined`.
- `anotado.scl`: `Type annotations are not permitted in .scl files.`, con o sin flag.
- `LIMITE: int = 3` en un `BUILD.bazel`: `syntax error at ':': type annotations are disallowed`.
- `--noexperimental_starlark_type_syntax`: el mismo `kata.bzl` deja de compilar (`type annotations are disallowed`).

Todo es experimental: un ruleset publicado que use anotaciones depende de un flag que puede cambiar.

## Kata 13: tooling

**buildifier `--mode=diff`** sobre `desordenado/`: ordena los `load` (labels absolutos antes que relativos) y los símbolos dentro de cada `load`; pone `name` primero; parte y **ordena** `srcs`; normaliza espacios. No toca la llamada posicional `doc_par("par", "a", "z")`.

**`--lint=warn`** añade: `positional-args` en `doc_par`; `load` (símbolo `DocInfo` sin usar); `module-docstring`; `unused-variable` para `_sin_usar` y para `y`.

**El duplicado.** Con `":par"` dos veces en `srcs`, Bazel rechaza el paquete: `Label '//katas/k13_tooling/desordenado:par' is duplicated in the 'srcs' attribute of rule 'todo'`. `buildifier --mode=fix` deja una sola aparición y el paquete carga. Un formateador que reordena y deduplica listas cambia el significado del archivo: para bien aquí, para mal en un atributo donde el orden importa.

**Lint sobre katas anteriores**: detecta sin ejecutar `string-iteration` (kata 06), `uninitialized` para `CONTADOR` y `z` (kata 07), `list-append` (katas 07 y 11), `overly-nested-depset` y `depset-union` (kata 11). El aviso `integer-division` dice que `/` para división entera está obsoleto en favor de `//`; en 9.3.1 `7 / 2` no es un error ni una división entera: devuelve `3.5`. El linter arrastra reglas de versiones antiguas del lenguaje.

**buildozer frente a query:**

```
buildozer 'print kind name' '//katas/k13_tooling:%doc_library'   →  base, fases, skyframe
bazel query 'kind(doc_library, //katas/k13_tooling:all)'          →  base, fases, manual, manual_base, manual_fases, skyframe
buildozer 'print kind capitulos' //katas/k13_tooling:manual       →  doc_set [base fases]
buildozer 'print srcs' //katas/k13_tooling:manual_base            →  rule 'manual_base' not found
```

buildozer trabaja sobre el **texto** del BUILD: ve una llamada a `doc_set`, no los tres targets que genera. `bazel query --output=build //katas/k13_tooling:manual_base` muestra `generator_function = "doc_set"` y `generator_name = "manual"`: así se va del target generado a la llamada que hay que editar. `-stdout` imprime el archivo resultante sin escribirlo.

**Documentación.** `starlark_doc_extract` es una regla nativa: produce un proto (`rule_info`, `provider_info`, `func_info`) sin dependencias. `stardoc` lo renderiza a Markdown; su primera construcción compila `protoc` (unas 1160 acciones en esta máquina), por eso el target lleva `manual`. La documentación sale de `doc =` en `rule`, `attr.*` y `provider`, y de la sección `Args:` de los docstrings de las funciones.
