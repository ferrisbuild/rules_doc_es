"""Kata 09: cuantas veces corre cada trozo de Starlark y en que fase."""

load(":base.bzl", "EXTENSION")

print("CARGA   defs.bzl (EXTENSION = %s)" % EXTENSION)

def _doc_impl(ctx):
    print("ANALISIS %s" % ctx.label)
    return []

_doc = rule(implementation = _doc_impl)

def doc(name):
    print("MACRO   doc(%s) en //%s" % (name, native.package_name()))
    _doc(name = name)
