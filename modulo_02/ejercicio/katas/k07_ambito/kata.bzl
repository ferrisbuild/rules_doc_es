"""Kata 07: ambito lexico, cierres y lo que una funcion anidada puede y no puede tocar."""

load("//katas:kata.bzl", "kata_rule")

CONTADOR = 0
ETIQUETAS = ["a"]

def _lambdas_en_comprension():
    return [[f() for f in [lambda: i for i in range(3)]]]

def _lambdas_en_bucle():
    fs = []
    for i in range(3):
        fs.append(lambda: i)
    return [[f() for f in fs]]

def _lambdas_con_captura():
    fabrica = lambda k: lambda: k
    por_fabrica = [fabrica(i) for i in range(3)]
    por_default = [lambda k = i: k for i in range(3)]
    return [[f() for f in por_fabrica], [f() for f in por_default]]

def _cierre_mutando_contenedor():
    estado = {"n": 0}
    historial = []

    def incrementar():
        estado["n"] += 1
        historial.append(estado["n"])

    incrementar()
    incrementar()
    return [estado, historial]

def _cierre_reasignando():
    n = 0

    def incrementar():
        n += 1
        return n

    return [incrementar()]

def _sombra_de_global():
    def local():
        CONTADOR = 5
        return CONTADOR

    return [local(), CONTADOR]

def _leer_global_y_luego_asignar():
    antes = CONTADOR
    CONTADOR = antes + 1
    return [CONTADOR]

def _aumentar_global():
    ETIQUETAS += ["b"]
    return [ETIQUETAS]

def _variable_de_comprension():
    x = "fuera"
    dentro = [x for x in range(3)]
    return [x, dentro]

def _variable_de_for():
    for z in range(3):
        pass
    return [z]

def _alias():
    a = [1]
    b = a
    b += [2]
    c = a
    c = c + [3]
    return [a, b, c]

def _funciones_como_valores():
    def nombrada():
        pass

    return [type(nombrada), type(lambda: 1), type(len), str(nombrada), nombrada == nombrada, (lambda: 1) == (lambda: 1)]

kata = kata_rule({
    "lambdas_en_comprension": _lambdas_en_comprension,
    "lambdas_en_bucle": _lambdas_en_bucle,
    "lambdas_con_captura": _lambdas_con_captura,
    "cierre_mutando_contenedor": _cierre_mutando_contenedor,
    "cierre_reasignando": _cierre_reasignando,
    "sombra_de_global": _sombra_de_global,
    "leer_global_y_luego_asignar": _leer_global_y_luego_asignar,
    "aumentar_global": _aumentar_global,
    "variable_de_comprension": _variable_de_comprension,
    "variable_de_for": _variable_de_for,
    "alias": _alias,
    "funciones_como_valores": _funciones_como_valores,
})
