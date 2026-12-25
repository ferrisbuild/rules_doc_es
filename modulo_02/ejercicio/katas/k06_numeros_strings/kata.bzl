"""Kata 06: enteros sin limite, floats, y strings que no son secuencias."""

load("//katas:kata.bzl", "kata_rule")

def _enteros():
    return [
        1 << 100,
        10000000000000000000 * 10000000000000000000,
        int("123456789012345678901234567890") * 2,
        type(1 << 100),
        7 // 2,
        -7 // 2,
        -7 % 3,
        7 / 2,
        type(7 / 2),
        int("ff", 16),
        int(-3.9),
        2 == 2.0,
        0.1 + 0.2,
    ]

def _potencia():
    total = 1
    for _ in range(10):
        total *= 2
    return [total]

def _strings():
    return [
        "abc".elems(),
        len("ñandú"),
        "abc"[::-1],
        "b" in "abc",
        "ab" * 3,
        "a,b,,c".split(","),
        "//pkg:nombre".partition(":"),
        "lib_core.md".removeprefix("lib_").removesuffix(".md"),
    ]

def _formato():
    etiqueta = Label("//docs:fases")
    return [
        "%s y %s" % ("a", [1, "x"]),
        "{} y {}".format("a", [1, "x"]),
        "%r %d %x %s" % ("a", 3, 255, None),
        "{b}-{a}-{0}".format("z", a = 1, b = 2),
        "%s" % [1, 2],
        "%d%%" % 50,
        "%s" % etiqueta,
        "{}".format(etiqueta),
        repr(etiqueta),
        str(etiqueta) == "//docs:fases",
    ]

def _iterar_string():
    return [c for c in "abc"]

def _porcentaje_con_tupla():
    return ["%s" % (1, 2)]

def _formato_con_ancho():
    return ["{:>5}".format("a")]

def _formato_con_atributo():
    return ["{0.titulo}".format(struct(titulo = "a"))]

def _sumar_string_e_int():
    return ["n=" + 1]

def _d_con_string():
    return ["%d" % "3"]

def _dividir_por_cero():
    return [1 // 0]

def _bool_mas_int():
    return [True + 1]

def _comparar_tipos():
    return [1 < "a"]

def _formato_correcto():
    etiqueta = Label("//docs:fases")
    return [
        " ".join([str(x) for x in [1, "x"]]),
        etiqueta == Label("//docs:fases"),
        str(etiqueta) == str(Label("//docs:fases")),
        etiqueta.package,
        etiqueta.name,
        "//%s:%s" % (etiqueta.package, etiqueta.name),
    ]

kata = kata_rule({
    "enteros": _enteros,
    "potencia": _potencia,
    "strings": _strings,
    "formato": _formato,
    "iterar_string": _iterar_string,
    "porcentaje_con_tupla": _porcentaje_con_tupla,
    "formato_con_ancho": _formato_con_ancho,
    "formato_con_atributo": _formato_con_atributo,
    "sumar_string_e_int": _sumar_string_e_int,
    "d_con_string": _d_con_string,
    "dividir_por_cero": _dividir_por_cero,
    "bool_mas_int": _bool_mas_int,
    "comparar_tipos": _comparar_tipos,
    "formato_correcto": _formato_correcto,
})
