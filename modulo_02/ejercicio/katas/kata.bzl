"""Infraestructura comun: convierte funciones Starlark en targets ejecutables que imprimen su resultado."""

def kata_rule(casos):
    """Crea una regla cuyo atributo `caso` elige que funcion de `casos` se evalua en analisis.

    Args:
        casos: dict nombre -> funcion sin argumentos que devuelve una lista de valores.
    Returns:
        Una regla ejecutable: `bazel run` imprime una linea por valor devuelto.
    """

    def _impl(ctx):
        lineas = [str(valor) for valor in casos[ctx.attr.caso]()]
        out = ctx.actions.declare_file(ctx.label.name + ".sh")
        ctx.actions.write(
            output = out,
            content = "#!/bin/sh\ncat <<'FIN_KATA'\n" + "\n".join(lineas) + "\nFIN_KATA\n",
            is_executable = True,
        )
        return [DefaultInfo(executable = out)]

    return rule(
        implementation = _impl,
        attrs = {"caso": attr.string(mandatory = True, values = sorted(casos.keys()))},
        executable = True,
    )

def casos(regla, ok = [], trampas = []):
    """Instancia un target por caso. Las trampas fallan en analisis y llevan `manual`.

    Args:
        regla: regla creada con `kata_rule`.
        ok: nombres de casos que analizan sin error.
        trampas: nombres de casos que fallan; quedan fuera de `//...`.
    """
    for nombre in ok:
        regla(name = nombre, caso = nombre)
    for nombre in trampas:
        regla(name = nombre, caso = nombre, tags = ["manual"])
