#!/usr/bin/env python3
"""Resume un perfil pprof de --starlark_cpu_profile sin dependencias externas.

Uso: python3 tools/pprof_top.py perfil.pprof [N]

Imprime tiempo propio (self) y acumulado (cum) por funcion Starlark. Decodifica a
mano el subconjunto de profile.proto que Bazel emite: sample(2), location(4),
function(5), string_table(6).
"""

import gzip
import sys
from collections import defaultdict


def varint(buf, pos):
    result = shift = 0
    while True:
        byte = buf[pos]
        pos += 1
        result |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return result, pos
        shift += 7


def fields(buf):
    pos = 0
    while pos < len(buf):
        key, pos = varint(buf, pos)
        number, wire = key >> 3, key & 7
        if wire == 0:
            value, pos = varint(buf, pos)
        elif wire == 2:
            size, pos = varint(buf, pos)
            value = buf[pos : pos + size]
            pos += size
        elif wire == 1:
            value = buf[pos : pos + 8]
            pos += 8
        elif wire == 5:
            value = buf[pos : pos + 4]
            pos += 4
        else:
            raise ValueError("wire type %d no soportado" % wire)
        yield number, wire, value


def packed(buf):
    pos, out = 0, []
    while pos < len(buf):
        value, pos = varint(buf, pos)
        out.append(value)
    return out


def repeated_ints(msg, number):
    out = []
    for num, wire, value in fields(msg):
        if num == number:
            out.extend(packed(value) if wire == 2 else [value])
    return out


def scalar(msg, number):
    for num, _, value in fields(msg):
        if num == number:
            return value
    return 0


def main():
    path = sys.argv[1]
    top = int(sys.argv[2]) if len(sys.argv) > 2 else 15
    with open(path, "rb") as f:
        raw = f.read()
    data = gzip.decompress(raw)
    samples, locations, functions, strings = [], {}, {}, []
    for num, _, value in fields(data):
        if num == 2:
            samples.append((repeated_ints(value, 1), repeated_ints(value, 2)))
        elif num == 4:
            line = scalar(value, 4)
            locations[scalar(value, 1)] = (scalar(line, 1), scalar(line, 2)) if line else (0, 0)
        elif num == 5:
            functions[scalar(value, 1)] = (scalar(value, 2), scalar(value, 4))
        elif num == 6:
            strings.append(value.decode("utf-8", "replace"))
    if not samples:
        print("perfil sin muestras: Starlark no consumio un periodo de muestreo completo (%d bytes en disco)" % len(raw))
        return

    def name(location_id):
        function_id, _ = locations[location_id]
        name_idx, file_idx = functions.get(function_id, (0, 0))
        return "%s (%s)" % (strings[name_idx], strings[file_idx].split("/")[-1])

    self_us, cum_us = defaultdict(int), defaultdict(int)
    total = 0
    for location_ids, values in samples:
        micros = values[0]
        total += micros
        self_us[name(location_ids[0])] += micros
        for frame in {name(loc) for loc in location_ids}:
            cum_us[frame] += micros
    print("total: %.1f ms en %d pilas distintas" % (total / 1000, len(samples)))
    print("%10s %10s  funcion" % ("self ms", "cum ms"))
    for frame, micros in sorted(cum_us.items(), key=lambda kv: -kv[1])[:top]:
        print("%10.1f %10.1f  %s" % (self_us[frame] / 1000, micros / 1000, frame))


if __name__ == "__main__":
    main()
