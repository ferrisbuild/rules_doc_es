"""Kata 10: select() es un valor opaco en loading y un valor normal en analisis."""

def _doc_modo_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "type(ctx.attr.srcs) = %s\nsrcs = %s\netiqueta = %s\n" % (
        type(ctx.attr.srcs),
        [f.basename for f in ctx.files.srcs],
        ctx.attr.etiqueta,
    ))
    return [DefaultInfo(files = depset([out]))]

doc_modo = rule(
    implementation = _doc_modo_impl,
    attrs = {
        "srcs": attr.label_list(allow_files = [".md"]),
        "etiqueta": attr.string(),
    },
)

def inspeccionar(valor):
    """Imprime lo que una macro legacy puede saber de `valor` sin romperse."""
    print("type   :", type(valor))
    print("str    :", str(valor))
    print("bool   :", bool(valor))
    print("dir    :", dir(valor))
    suma = ["intro.md"] + valor + ["intro.md"]
    print("suma   :", type(suma), suma)
    print("iguales:", valor == valor, valor == ["final.md"])

def doc_ordenado(name, srcs):
    """Macro legacy que asume que `srcs` es una lista."""
    doc_modo(
        name = name,
        srcs = sorted(srcs),
    )

def _doc_ordenado_bien_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "srcs = %s\n" % sorted([f.basename for f in ctx.files.srcs]))
    return [DefaultInfo(files = depset([out]))]

doc_ordenado_bien = rule(
    implementation = _doc_ordenado_bien_impl,
    attrs = {"srcs": attr.label_list(allow_files = [".md"])},
)
