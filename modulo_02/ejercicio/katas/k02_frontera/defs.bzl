"""Kata 02: que cruza congelado la frontera entre BUILD, regla y dependencia."""

TitulosInfo = provider(fields = {"titulos": "list[str]", "indice": "dict[str, int]"})

def con_extra(lista):
    lista.append("anadido por la macro")
    return lista

def _doc_titulos_impl(ctx):
    titulos = list(ctx.attr.titulos)
    info = TitulosInfo(titulos = titulos, indice = {t: i for i, t in enumerate(titulos)})
    titulos.append("anadido despues de crear el provider")
    return [info]

doc_titulos = rule(
    implementation = _doc_titulos_impl,
    attrs = {"titulos": attr.string_list()},
)

def _doc_indice_impl(ctx):
    info = ctx.attr.dep[TitulosInfo]
    modo = ctx.attr.modo
    if modo == "leer":
        vistos = info.titulos
    elif modo == "mutar_attr":
        ctx.attr.extra.append("z")
        vistos = ctx.attr.extra
    elif modo == "mutar_provider":
        info.titulos.append("z")
        vistos = info.titulos
    elif modo == "mutar_dict":
        info.indice["z"] = 99
        vistos = info.indice.keys()
    else:
        vistos = info.titulos + ctx.attr.extra
        vistos.append("z")
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "\n".join(vistos) + "\n")
    return [DefaultInfo(files = depset([out]))]

doc_indice = rule(
    implementation = _doc_indice_impl,
    attrs = {
        "dep": attr.label(providers = [TitulosInfo], mandatory = True),
        "extra": attr.string_list(),
        "modo": attr.string(values = ["leer", "mutar_attr", "mutar_provider", "mutar_dict", "copiar"], mandatory = True),
    },
)

RegistroInfo = provider(fields = {"nombres": "depset[str]"})

def _registrado_impl(ctx):
    heredados = [dep[RegistroInfo].nombres for dep in ctx.attr.deps]
    nombres = depset([ctx.label.name], transitive = heredados)
    return [RegistroInfo(nombres = nombres)]

registrado = rule(
    implementation = _registrado_impl,
    attrs = {"deps": attr.label_list(providers = [RegistroInfo])},
)

def _listar_registro_impl(ctx):
    nombres = depset(transitive = [dep[RegistroInfo].nombres for dep in ctx.attr.deps])
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "\n".join(nombres.to_list()) + "\n")
    return [DefaultInfo(files = depset([out]))]

listar_registro = rule(
    implementation = _listar_registro_impl,
    attrs = {"deps": attr.label_list(providers = [RegistroInfo])},
)
