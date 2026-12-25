"""Kata 08: implementacion. Solo `//katas/k08_load/publico` puede cargar este archivo."""

visibility(["//katas/k08_load/publico"])

def _normalizar(titulo):
    return titulo.strip().lower().replace(" ", "_")

def slug(titulo):
    return _normalizar(titulo)

FORMATOS = ["md", "txt"]
