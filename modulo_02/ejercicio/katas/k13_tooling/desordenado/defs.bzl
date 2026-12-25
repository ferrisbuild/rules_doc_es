load("//katas/k13_tooling:defs.bzl", "doc_library", "DocInfo")
def doc_par(name, a, b, visibility=None):
    for x in [a,b]:
        doc_library(name = name + "_" + x, srcs = [x + ".md"])
    native.filegroup(name=name, srcs=[name + "_" + a, name + "_" + b], visibility = visibility)
def _sin_usar(x):
    y = 1
    return x
