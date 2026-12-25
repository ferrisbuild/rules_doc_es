"""Kata 09: extension minima que crea el repo `generado`."""

load(":comun.bzl", "CONTENIDO")

def _repo_impl(rctx):
    print("REPO    generado")
    rctx.file("BUILD.bazel", 'exports_files(["v.txt"])\n')
    rctx.file("v.txt", CONTENIDO)

_repo = repository_rule(implementation = _repo_impl)

def _fases_ext_impl(_mctx):
    print("EXT     fases_ext")
    _repo(name = "generado")

fases_ext = module_extension(implementation = _fases_ext_impl)
