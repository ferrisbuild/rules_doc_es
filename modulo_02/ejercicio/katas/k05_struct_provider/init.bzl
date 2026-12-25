"""Kata 05, segunda parte: el parametro init de provider()."""

load("//katas:kata.bzl", "kata_rule")

SinInitInfo = provider(fields = ["titulo", "secciones"])

def _init_doc(*, titulo, secciones = []):
    if type(titulo) != "string" or not titulo:
        fail("titulo debe ser un string no vacio, recibi %r" % (titulo,))
    return {"titulo": titulo, "secciones": depset(secciones)}

DocInfo, _doc_crudo = provider(fields = ["titulo", "secciones"], init = _init_doc)

def _init_posicional(titulo, secciones = 0):
    return {"titulo": titulo.upper(), "secciones": secciones}

PosicionalInfo, _posicional_crudo = provider(fields = ["titulo", "secciones"], init = _init_posicional)

MalTipoInfo, _mal_tipo_crudo = provider(fields = ["titulo"], init = lambda titulo: [titulo])
CampoDeMasInfo, _campo_de_mas_crudo = provider(fields = ["titulo"], init = lambda titulo: {"titulo": titulo, "autor": "x"})
CampoDeMenosInfo, _campo_de_menos_crudo = provider(fields = ["titulo", "secciones"], init = lambda titulo: {"titulo": titulo})

def _que_devuelve():
    par = provider(fields = ["a"], init = lambda a: {"a": a})
    return [type(SinInitInfo), type(par), len(par), type(par[0]), type(par[1]), str(par[1])]

def _normaliza():
    p = DocInfo(titulo = "a", secciones = ["x", "y"])
    q = DocInfo(titulo = "b")
    return [type(p.secciones), p.secciones.to_list(), q.secciones.to_list(), p]

def _posicional():
    return [PosicionalInfo("minusculas"), PosicionalInfo("a", 3), PosicionalInfo(titulo = "k")]

def _crudo_se_salta_init():
    crudo = _doc_crudo(titulo = "", secciones = ["sin", "depset"])
    normal = DocInfo(titulo = "a")
    return [
        crudo,
        type(crudo.secciones),
        _doc_crudo(titulo = "a", secciones = depset()) == normal,
        _doc_crudo(titulo = "solo titulo"),
    ]

def _misma_identidad():
    por_init = PosicionalInfo("a", 1)
    por_crudo = _posicional_crudo(titulo = "A", secciones = 1)
    return [por_init == por_crudo, str(PosicionalInfo), type(por_init)]

def _campo_obligatorio():
    return [DocInfo(secciones = ["x"])]

def _validacion():
    return [DocInfo(titulo = "")]

def _argumento_desconocido():
    return [DocInfo(titulo = "a", autor = "x")]

def _posicional_no_aceptado():
    return [DocInfo("a")]

def _init_no_devuelve_dict():
    return [MalTipoInfo("a")]

def _init_campo_de_mas():
    return [CampoDeMasInfo("a")]

def _init_campo_de_menos():
    p = CampoDeMenosInfo("a")
    return [p, hasattr(p, "secciones")]

def _crudo_posicional():
    return [_doc_crudo("a")]

def _crudo_campo_desconocido():
    return [_doc_crudo(titulo = "a", autor = "x")]

kata_init = kata_rule({
    "que_devuelve": _que_devuelve,
    "normaliza": _normaliza,
    "posicional": _posicional,
    "crudo_se_salta_init": _crudo_se_salta_init,
    "misma_identidad": _misma_identidad,
    "init_campo_de_menos": _init_campo_de_menos,
    "campo_obligatorio": _campo_obligatorio,
    "validacion": _validacion,
    "argumento_desconocido": _argumento_desconocido,
    "posicional_no_aceptado": _posicional_no_aceptado,
    "init_no_devuelve_dict": _init_no_devuelve_dict,
    "init_campo_de_mas": _init_campo_de_mas,
    "crudo_posicional": _crudo_posicional,
    "crudo_campo_desconocido": _crudo_campo_desconocido,
})
