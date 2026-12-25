"""Modulo 1: una regla minima que ejercita las tres fases de Bazel."""

DocInfo = provider(
    doc = "Documentos markdown que fluyen transitivamente por el grafo.",
    fields = {
        "transitive_docs": "depset[File] en orden postorder (dependencias antes que dependientes).",
    },
)

def _doc_library_impl(ctx):
    transitive = [dep[DocInfo].transitive_docs for dep in ctx.attr.deps]
    docs = depset(
        direct = ctx.files.srcs,
        transitive = transitive,
        order = "postorder",
    )
    return [
        DefaultInfo(files = depset(ctx.files.srcs)),
        DocInfo(transitive_docs = docs),
    ]

doc_library = rule(
    implementation = _doc_library_impl,
    doc = "Agrupa documentos y propaga el cierre transitivo sin ejecutar ninguna accion.",
    attrs = {
        "srcs": attr.label_list(allow_files = [".md"]),
        "deps": attr.label_list(providers = [DocInfo]),
    },
    provides = [DocInfo],
)

def _doc_bundle_impl(ctx):
    inputs = depset(
        transitive = [dep[DocInfo].transitive_docs for dep in ctx.attr.deps],
        order = "postorder",
    )
    out = ctx.actions.declare_file(ctx.label.name + ".md")

    args = ctx.actions.args()
    args.add(out)
    args.add_all(inputs)

    ctx.actions.run(
        executable = ctx.executable.concat,
        arguments = [args],
        inputs = inputs,
        outputs = [out],
        mnemonic = "DocConcat",
        progress_message = "Concatenando %{label}",
    )
    return [DefaultInfo(files = depset([out]))]

doc_bundle = rule(
    implementation = _doc_bundle_impl,
    doc = "Concatena el cierre transitivo de sus deps en un unico archivo.",
    attrs = {
        "deps": attr.label_list(providers = [DocInfo], mandatory = True),
        "concat": attr.label(
            default = "//tools:concat.sh",
            executable = True,
            allow_single_file = True,
            cfg = "exec",
        ),
    },
)
