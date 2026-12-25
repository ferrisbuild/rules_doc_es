"""Kata 04: orden de iteracion de dict y set, y que puede ser clave."""

load("//katas:kata.bzl", "kata_rule")

def _dict_insercion():
    d = {"z": 1, "a": 2}
    d["m"] = 3
    d["z"] = 9
    d.pop("a")
    d["a"] = 4
    return [d, d.keys(), sorted(d), {"a": 1, "b": 2} == {"b": 2, "a": 1}]

def _dict_fusion():
    base = {"b": 1, "a": 2}
    actualizado = dict(base, c = 3)
    actualizado.update({"b": 9, "0": 0})
    union = {"x": 1} | {"a": 2, "x": 3}
    primero = dict(actualizado).popitem()
    return [actualizado, union, primero, dict(sorted(actualizado.items()))]

def _set_basico():
    s = set(["z", "a", "z", "m"])
    s.add("b")
    return [type(s), s, list(s), sorted(s), s == set(["a", "b", "m", "z"]), "a" in s]

def _set_algebra():
    a = set([3, 1, 2])
    b = set([2, 9])
    return [a | b, b | a, a & b, a - b, a ^ b, (a | b) == (b | a)]

def _dedup_sin_set():
    vistos = {}
    for x in ["z", "a", "z", "m", "a"]:
        vistos[x] = True
    return [vistos.keys()]

def _claves_validas():
    d = {1: "int", "1": "str", (1, 2): "tupla", True: "bool", None: "none"}
    return [d, len(d)]

def _clave_float():
    return [{1: "int", 1.0: "float"}]

def _clave_repetida():
    return [{"a": 1, "a": 2}]

def _clave_lista():
    return [{[1]: "lista"}]

def _clave_set():
    return [{set([1]): "set"}]

def _clave_tupla_con_lista():
    return [{(1, [2]): "tupla"}]

def _ordenar_mixto():
    return [sorted([1, "a"])]

def _hash_de_int():
    return [hash("abc"), hash(1)]

def _orden_estable():
    a = set(["z", "a"])
    b = set(["m", "a"])
    return [
        " ".join(a | b),
        " ".join(b | a),
        " ".join(sorted(a | b)),
        " ".join(sorted(b | a)),
        json.encode(sorted(a | b)),
    ]

kata = kata_rule({
    "dict_insercion": _dict_insercion,
    "dict_fusion": _dict_fusion,
    "set_basico": _set_basico,
    "set_algebra": _set_algebra,
    "dedup_sin_set": _dedup_sin_set,
    "claves_validas": _claves_validas,
    "clave_float": _clave_float,
    "clave_repetida": _clave_repetida,
    "clave_lista": _clave_lista,
    "clave_set": _clave_set,
    "clave_tupla_con_lista": _clave_tupla_con_lista,
    "ordenar_mixto": _ordenar_mixto,
    "hash_de_int": _hash_de_int,
    "orden_estable": _orden_estable,
})
