"""Kata 03: terminacion garantizada. Sin recursion, sin while, sin mutar lo que iteras."""

load("//katas:kata.bzl", "kata_rule")

def _factorial(n):
    return 1 if n <= 1 else n * _factorial(n - 1)

def _par(n):
    return True if n == 0 else _impar(n - 1)

def _impar(n):
    return False if n == 0 else _par(n - 1)

def _aplica(f, n):
    return f(f, n - 1) if n else 0

def _factorial_iterativo(n):
    total = 1
    for i in range(2, n + 1):
        total *= i
    return total

def _recorrer_arbol(arbol):
    # Sustituto de la recursion: pila explicita y un limite superior de iteraciones.
    pendientes = [arbol]
    hojas = []
    for _ in range(1000):
        if not pendientes:
            break
        nodo = pendientes.pop()
        if type(nodo) == "list":
            pendientes.extend(reversed(nodo))
        else:
            hojas.append(nodo)
    return hojas

def _collatz(n):
    pasos = 0
    for _ in range(1 << 20):
        if n == 1:
            return pasos
        n = n // 2 if n % 2 == 0 else 3 * n + 1
        pasos += 1
    fail("limite de iteraciones agotado")

def _directa():
    return [_factorial(5)]

def _mutua():
    return [_par(4)]

def _por_parametro():
    return [_aplica(_aplica, 3)]

def _iterativo():
    return [_factorial_iterativo(25), _recorrer_arbol(["a", ["b", ["c", "d"]], "e"]), _collatz(27)]

def _rango_enorme():
    return [len(range(1 << 40))]

def _mutar_iterando():
    xs = [1, 2, 3]
    for x in xs:
        xs.append(x)
    return [xs]

def _mutar_dict_iterando():
    d = {"a": 1}
    for k in d:
        d[k + "x"] = 1
    return [d]

def _mutar_copia():
    xs = [1, 2, 3]
    for x in list(xs):
        xs.append(x)
    d = {"a": 1}
    for k in d.keys():
        d[k + "x"] = 1
    return [xs, d]

kata = kata_rule({
    "directa": _directa,
    "mutua": _mutua,
    "por_parametro": _por_parametro,
    "iterativo": _iterativo,
    "rango_enorme": _rango_enorme,
    "mutar_iterando": _mutar_iterando,
    "mutar_dict_iterando": _mutar_dict_iterando,
    "mutar_copia": _mutar_copia,
})
