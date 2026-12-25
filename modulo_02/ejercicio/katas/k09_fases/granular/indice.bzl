"""Kata 09, radio de carga: un archivo por pieza."""

def indice(nombres):
    return ["%d. %s" % (i + 1, nombre) for i, nombre in enumerate(nombres)]
