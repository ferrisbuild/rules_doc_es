"""Kata 01: cuando se congela un valor global y quien puede mutarlo."""

load("//katas:kata.bzl", "kata_rule")

REGISTRO = ["a"]
REGISTRO.append("b")

def registrar(nombre):
    REGISTRO.append(nombre)

registrar("c")

def _acumula(x = []):
    x.append(len(x))
    return x

_acumula()
_acumula()
VISTO_EN_CARGA = _acumula()

def _leer():
    return [REGISTRO]

def _mutar():
    registrar("d")
    return [REGISTRO]

def _copiar():
    copia = list(REGISTRO)
    copia.append("d")
    return [copia, REGISTRO]

def _default_carga():
    return [VISTO_EN_CARGA, _acumula(["propia"])]

def _default_analisis():
    return [_acumula()]

def _interior():
    caja = struct(items = [1])
    caja.items.append(2)
    tupla = (1, [2])
    tupla[1].append(3)
    return [caja, tupla]

def _acumula_bien(x = None):
    if x == None:
        x = []
    x.append(len(x))
    return x

def _default_none():
    return [_acumula_bien(), _acumula_bien(), _acumula_bien(["propia"])]

kata = kata_rule({
    "leer": _leer,
    "mutar": _mutar,
    "copiar": _copiar,
    "default_carga": _default_carga,
    "default_analisis": _default_analisis,
    "interior": _interior,
    "default_none": _default_none,
})
