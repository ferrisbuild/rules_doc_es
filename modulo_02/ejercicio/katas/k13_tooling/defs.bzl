"""Kata 13: una regla documentada, materia prima para stardoc y starlark_doc_extract."""

DocInfo = provider(
    doc = "Documentos Markdown de un target y de sus dependencias.",
    fields = {
        "transitive_docs": "depset[File] en postorder: primero las dependencias.",
    },
)

def _doc_library_impl(ctx):
    docs = depset(
        direct = ctx.files.srcs,
        transitive = [dep[DocInfo].transitive_docs for dep in ctx.attr.deps],
        order = "postorder",
    )
    return [DefaultInfo(files = depset(ctx.files.srcs)), DocInfo(transitive_docs = docs)]

doc_library = rule(
    implementation = _doc_library_impl,
    doc = "Agrupa archivos `.md` y propaga los de sus dependencias en `DocInfo`.",
    attrs = {
        "srcs": attr.label_list(
            allow_files = [".md"],
            doc = "Archivos Markdown propios de este target.",
        ),
        "deps": attr.label_list(
            providers = [DocInfo],
            doc = "Otros `doc_library` de los que depende.",
        ),
    },
    provides = [DocInfo],
)

def doc_set(name, capitulos, **kwargs):
    """Declara un `doc_library` por capitulo y uno agregado.

    Args:
        name: nombre del target agregado.
        capitulos: lista de nombres; cada uno espera un archivo `<capitulo>.md`.
        **kwargs: atributos comunes, por ejemplo `visibility` o `tags`.
    """
    for capitulo in capitulos:
        doc_library(
            name = "%s_%s" % (name, capitulo),
            srcs = [capitulo + ".md"],
            **kwargs
        )
    doc_library(
        name = name,
        deps = [":%s_%s" % (name, capitulo) for capitulo in capitulos],
        **kwargs
    )
