"""Kata 08: fachada publica. Reexporta `slug`; carga `FORMATOS` pero no lo reexporta."""

load("//katas/k08_load/privado:impl.bzl", "FORMATOS", _slug = "slug")

slug = _slug

def formatos_soportados():
    return FORMATOS
