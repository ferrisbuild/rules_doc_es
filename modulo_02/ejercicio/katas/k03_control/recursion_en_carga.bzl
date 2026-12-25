def _bajar(n):
    return _bajar(n - 1) + 1 if n else 0

PROFUNDIDAD = _bajar(3)
