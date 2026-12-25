"""Kata 11: el mismo resultado con costes distintos. Mide, no supongas."""

def concat(n):
    xs = []
    for i in range(n):
        xs = xs + [i]
    return xs

def _aumentada(n):
    xs = []
    for i in range(n):
        xs += [i]
    return xs

def _append(n):
    xs = []
    for i in range(n):
        xs.append(i)
    return xs

def _comprension(n):
    return [i for i in range(n)]

def _str_concat(n):
    s = ""
    for _ in range(n):
        s += "x"
    return s

def _str_join(n):
    return "".join(["x" for _ in range(n)])

def _dict_copia(n):
    d = {}
    for i in range(n):
        d = dict(d, **{str(i): i})
    return d

def _depset_transitive(n):
    return depset(transitive = [depset([i]) for i in range(n)]).to_list()

def _depset_tolist(n):
    d = depset()
    for i in range(n):
        d = depset(d.to_list() + [i])
    return d.to_list()

def _depset_cadena(n):
    d = depset()
    for i in range(n):
        d = depset([i], transitive = [d])
    return d.to_list()

def _depset_suma(n):
    d = depset()
    for i in range(n):
        d = d + depset([i])
    return d.to_list()

MODOS = {
    "concat": concat,
    "aumentada": _aumentada,
    "append": _append,
    "comprension": _comprension,
    "str_concat": _str_concat,
    "str_join": _str_join,
    "dict_copia": _dict_copia,
    "depset_transitive": _depset_transitive,
    "depset_tolist": _depset_tolist,
    "depset_cadena": _depset_cadena,
    "depset_suma": _depset_suma,
}

def _coste_impl(ctx):
    resultado = MODOS[ctx.attr.modo](ctx.attr.n)
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "%s n=%d len=%d\n" % (ctx.attr.modo, ctx.attr.n, len(resultado)))
    return [DefaultInfo(files = depset([out]))]

coste = rule(
    implementation = _coste_impl,
    attrs = {
        "modo": attr.string(values = MODOS.keys(), mandatory = True),
        "n": attr.int(mandatory = True),
    },
)
