"""Kata 12: anotaciones de tipo. Que acepta el parser y que comprueba (y cuando)."""

load("//katas:kata.bzl", "kata_rule")

def _repetir(texto: str, veces: int = 2) -> str:
    return texto * veces

def _contar(palabras: list[str], pesos: dict[str, int] | None = None) -> int:
    return len(palabras) + len(pesos or {})

def _titulo(numero: int) -> str:
    return numero

def _con_local(numero: int) -> int:
    texto: str = numero
    return texto

def _correcto():
    return [_repetir("ab"), _contar(["a", "b"])]

def _argumento_malo():
    return [_repetir(3, 2)]

def _elemento_malo():
    return [_contar([1, 2, 3])]

def _retorno_malo():
    return [_titulo(7)]

def _local_mal_anotada():
    return [_con_local(7)]

kata = kata_rule({
    "correcto": _correcto,
    "argumento_malo": _argumento_malo,
    "elemento_malo": _elemento_malo,
    "retorno_malo": _retorno_malo,
    "local_mal_anotada": _local_mal_anotada,
})
