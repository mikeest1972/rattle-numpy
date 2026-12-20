#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Prints what examples/matmul should print, so the Rattle output can be diffed against it.

It computes with plain Python and wraps to int64 as NumPy does. If NumPy is installed, it also
checks every answer against NumPy itself.
"""

import sys

try:
    import numpy as np
except ImportError:
    np = None


def wrap64(x):
    """Two's-complement wraparound at 64 bits, as NumPy's int64 does."""
    x &= (1 << 64) - 1
    return x - (1 << 64) if x >= 1 << 63 else x


def matmul(a, b):
    """None where NumPy raises, as the Rattle library returns."""
    if len(a[0]) != len(b):
        return None
    out = []
    for row in a:
        out_row = []
        for j in range(len(b[0])):
            acc = 0
            for t in range(len(b)):
                acc = wrap64(acc + wrap64(row[t] * b[t][j]))
            out_row.append(acc)
        out.append(out_row)
    return out


def check_numpy(a, b, got):
    if np is None:
        return
    with np.errstate(all="ignore"):
        try:
            want = (np.array(a, dtype=np.int64) @ np.array(b, dtype=np.int64)).tolist()
        except ValueError:
            want = None
    if want != got:
        sys.exit(f"NumPy disagrees: {want} != {got}")


def show(label, m):
    print(f"{label}:")
    for row in m:
        print("  [" + "".join(f" {x}" for x in row) + " ]")


def product(label, a, b, refusal):
    c = matmul(a, b)
    check_numpy(a, b, c)
    if c is None:
        print(refusal)
    else:
        show(label, c)


A = [[0, 1, 2], [3, 4, 5]]
B = [[0, 1], [2, 3], [4, 5]]
AT = [list(col) for col in zip(*A)]

show("A", A)
show("B", B)
product("A @ B", A, B, "A @ B: shapes don't fit")
product("A @ A.T", A, AT, "A @ A.T: shapes don't fit")
product("rotate (3, 1) by 90 degrees", [[0, -1], [1, 0]], [[3], [1]], "rotation: shapes don't fit")
product(
    "A @ A",
    A,
    A,
    "A @ A: None (NumPy raises ValueError: matmul: Input operand 1 has a mismatch)",
)
product("[[2**62]] @ [[4]] (wraps)", [[1 << 62]], [[4]], "wrap: shapes don't fit")
