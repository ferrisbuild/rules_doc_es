"""Kata 05: struct frente a instancia de provider."""

load("//katas:kata.bzl", "kata_rule")

DocInfo = provider(fields = ["titulo", "secciones"])
OtroInfo = provider(fields = ["titulo", "secciones"])
LibreInfo = provider()

ConInitInfo, _nuevo_con_init = provider(fields = ["titulo", "secciones"], init = lambda titulo: {"titulo": titulo.upper(), "secciones": 0})

def _igualdad():
    s1 = struct(titulo = "a", secciones = [1])
    s2 = struct(secciones = [1], titulo = "a")
    p1 = DocInfo(titulo = "a", secciones = [1])
    p2 = DocInfo(titulo = "a", secciones = [1])
    otro = OtroInfo(titulo = "a", secciones = [1])
    return [s1 == s2, p1 == p2, p1 == otro, s1 == p1]

def _identidad():
    p = DocInfo(titulo = "a", secciones = 1)
    libre = LibreInfo(cualquier = 1, cosa = 2)
    return [type(struct()), type(p), type(DocInfo), str(p), str(DocInfo), dir(p), libre, ConInitInfo("minusculas")]

def _json():
    s = struct(titulo = "a", secciones = [1], anidado = struct(k = None), mapa = {"x": 1.5})
    p = DocInfo(titulo = "a", secciones = (1, 2))
    texto = json.encode(s)
    return [texto, json.encode(p), json.decode(texto), type(json.decode(texto)), json.encode_indent({"b": 1, "a": [True]})]

def _como_clave():
    return [{struct(a = 1, b = (2,)): "struct", DocInfo(titulo = "a", secciones = 0): "provider", DocInfo: "el provider mismo"}]

def _suma():
    return [struct(a = 1) + struct(b = 2)]

def _clave_mutable():
    return [{struct(a = [1]): "no"}]

def _asignar_campo():
    s = struct(a = 1)
    s.a = 2
    return [s]

def _campo_no_declarado():
    return [DocInfo(titulo = "a", autor = "x")]

def _campo_omitido():
    p = DocInfo(titulo = "a")
    return [p, hasattr(p, "secciones"), p.secciones]

def _to_json():
    return [struct(a = 1).to_json()]

def _json_de_depset():
    return [json.encode(struct(archivos = depset(["a"])))]

def _comparar():
    return [struct(a = 1) < struct(a = 2)]

def _suma_solapada():
    return [struct(a = 1) + struct(a = 2)]

def _init_posicional():
    return [DocInfo("a", 0)]

kata = kata_rule({
    "igualdad": _igualdad,
    "identidad": _identidad,
    "json": _json,
    "como_clave": _como_clave,
    "suma": _suma,
    "clave_mutable": _clave_mutable,
    "asignar_campo": _asignar_campo,
    "campo_no_declarado": _campo_no_declarado,
    "campo_omitido": _campo_omitido,
    "to_json": _to_json,
    "json_de_depset": _json_de_depset,
    "comparar": _comparar,
    "suma_solapada": _suma_solapada,
    "init_posicional": _init_posicional,
})
