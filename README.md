# rattle-numpy

**NumPy-style n-dimensional arrays for [Rattle](https://github.com/anthropics/rattle), where every function states exactly what it returns.**

`np.zeros`, `np.arange`, `reshape`, `.T`, `a[i, j]`, `+ - *`, `sum`, `max`, `np.dot` and `@`, written in Rattle with contracts. A shape mismatch or an out-of-range index is a `None` the type system makes you handle, never a crash or a silent read past the end of a buffer.

> [!IMPORTANT]
> **Proof status: contracts written, proofs not yet checked.** This is an MVP. Every function has its contract and every loop its invariant, but the crate hasn't been run through Rattle's prover yet, so treat the contracts as the specification it aims to meet, not as a verified result. See [Proof status](#proof-status).

> Unofficial. Not affiliated with or endorsed by Anthropic or the NumPy project.

## Why

NumPy's bugs are rarely in its math. They are shape errors, off-by-one indexing and silent integer overflow, which show up at run time, far from the line that caused them. Rattle lets a library say in its signature what it does, and the compiler checks the code against it. So instead of documentation that says what `reshape` should do, the contract is part of the function:

```rattle
/// `a.reshape(shape)`. It gives the array back unchanged if the sizes differ.
pub fn reshape(mut self, shape: &[usize]) -> Result<NdArray, NdArray>
    ensures {
        specs.OkIf result (specs.product shape.now ≡ length self.data) (specs.array shape.now self.data) self
    }
```

Read it as: the result is `Ok` exactly when the new shape holds as many elements as the array, and then it has the new shape and the same elements. Otherwise it is `Err` holding the original array.

The array type carries an invariant that every function must keep:

```rattle
pub struct NdArray {
    shape: Vec<usize>,
    data: Vec<i64>,
    ghost sized: { length data ≡ specs.product shape },
}
```

That one line is why `get` needs no bounds check on the buffer: an index that fits the shape always fits the data.

## NumPy, side by side

| NumPy | rattle-numpy | When NumPy fails, this returns |
|---|---|---|
| `np.zeros((2, 3), dtype=np.int64)` | `zeros(&[2, 3])` | `None` if the size overflows |
| `np.ones(shape)`, `np.full(shape, v)` | `ones(&shape)`, `full(&shape, v)` | `None` if the size overflows |
| `np.arange(n)` | `arange(n)` | n/a |
| `np.array(data).reshape(shape)` | `from_vec(&shape, data)` | `Err(data)` |
| `a.shape`, `a.ndim`, `a.size` | `a.shape()`, `a.ndim()`, `a.size()` | n/a |
| `a[1, 2]` | `a.get(&[1, 2])` | `None` instead of `IndexError` |
| `a.reshape(4, 2)` | `a.reshape(&[4, 2])` | `Err(a)` instead of `ValueError` |
| `a.ravel()` | `a.ravel()` | n/a |
| `a.T` (2-D) | `a.transpose()` | `None` unless 2-D |
| `a + b`, `a - b`, `a * b` | `a.add(&b)`, `a.sub(&b)`, `a.mul(&b)` | `None` if shapes differ |
| `a + 3`, `a * 2` | `a.scalar(3, Op::Add)`, `a.scalar(2, Op::Mul)` | n/a |
| `a.sum()` | `a.sum()` | n/a (wraps, as NumPy's `int64` does) |
| `a.max()`, `a.min()` | `a.max()`, `a.min()` | `None` for an empty array |
| `np.dot(u, v)` | `u.dot(&v)` | `None` unless two vectors of one length |
| `a @ b` | `a.matmul(&b)` | `None` unless `n × k` and `k × m` |

The tests in [`ndarray/src/tests.rt`](ndarray/src/tests.rt) each check an answer that NumPy gives, with the Python beside it.

## What the contracts promise

Contracts are written in AnTT, and the definitions they use are all in [`ndarray/specs/Lib.antt`](ndarray/specs/Lib.antt), about 150 lines. A few, in plain words:

| Function | Contract, in words |
|---|---|
| `zeros(shape)` | `Some` exactly when the size fits in a `usize`, and then every element is 0 |
| `get(index)` | `Some` exactly when the index has one coordinate per axis, each in range, and then it is the element at the row-major offset |
| `add(b)` | `Some` exactly when the shapes are equal, and then element `i` is `a[i] + b[i]` wrapped to 64 bits |
| `sum()` | The exact total wrapped to 64 bits, **and the exact total whenever it fits in an `i64`** |
| `max()` | `None` for an empty array, else the largest element |
| `transpose()` | `Some` exactly for a matrix, and then entry `(j, i)` is entry `(i, j)` of the input |
| `matmul(b)` | `Some` exactly when the shapes are `n × k` and `k × m`, and then entry `(i, j)` is the dot product of row `i` and column `j` |

Integer overflow is part of the contract, not undefined behavior: `wrapped 64` is two's-complement wraparound, the same as NumPy's `int64`.

## Proof status

| Part | Status |
|---|---|
| Contracts on every public function | Written |
| Specification, `specs/Lib.antt` | Written |
| Loop invariants, `proofs/Invariants.antt` | Written for every loop |
| Helper lemmas, `proofs/Lib.antt` | Four written |
| Prover run | **Not yet.** It hasn't been compiled or checked. |
| Tests | Written, not yet run |

The goals expected to need handwritten lemmas, beyond the default tactic:

- **Wrapping arithmetic.** `wrapped 64 (a + wrapped 64 b) ≡ wrapped 64 (a + b)`, and `wrapped 64 x ≡ x` when `x` fits. These carry `sum`'s two clauses.
- **Row-major offsets.** That Horner's rule keeps the offset below the product of the axes done so far, for `get`.
- **Index arithmetic in `transpose` and `matmul`.** That `i * cols + j < rows * cols` when `i < rows` and `j < cols`.
- **Bridging `get` to its spec,** through `offset_of`'s contract and the array's invariant.

Rattle's build refuses any of these that fail, so when the prover runs, this table becomes either a green build or a list of open goals.

## Building

You need [Rattle's compiler](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-from-source), which officially needs x86-64 Linux. Clone this repo next to a checkout of `anthropics/rattle`, or change the path in [`MODULE.bazel`](MODULE.bazel), then:

```sh
bazel build //ndarray                 # build and prove the library
bazel test //ndarray:ndarray_test     # run the tests
bazel run //examples/demo             # print a short tour
bazel run //ndarray:ndarray.dev       # recheck only what changed, while working on proofs
```

To try it without proofs: `rattle build --unproved`, as in [Rattle's README](https://github.com/anthropics/rattle/blob/main/rattle/README.md#building-without-proofs).

### Matrix multiplication example

[`examples/matmul`](examples/matmul/src/main.rt) multiplies a few matrices, shows a shape mismatch coming back as `None`, and shows `int64` wrapping. [`scripts/run_matmul.sh`](scripts/run_matmul.sh) builds and runs it, then diffs its output against [`scripts/matmul_reference.py`](scripts/matmul_reference.py), which computes the same answers in plain Python and checks them with NumPy if it is installed.

```sh
scripts/run_matmul.sh unproved   # or with no argument, to build with proofs
```

## Layout

| Path | Contents |
|---|---|
| [`ndarray/src/lib.rt`](ndarray/src/lib.rt) | The code and its contracts |
| [`ndarray/specs/Lib.antt`](ndarray/specs/Lib.antt) | What the contracts mean: the whole specification |
| [`ndarray/proofs/`](ndarray/proofs) | Loop invariants, lemmas and the default tactic |
| [`ndarray/src/tests.rt`](ndarray/src/tests.rt) | Tests that compare with NumPy |
| [`examples/demo`](examples/demo) | A short program that prints a tour |

## Design choices

- **`i64` only, for now.** It matches NumPy's default integer type, and integer contracts are far easier to prove than floating-point ones. `f64` arrays are next on the roadmap.
- **Row-major and contiguous.** Every array owns a C-order buffer. There are no strided views yet, so `transpose` copies.
- **`Option` and `Result` instead of exceptions.** Rattle has no unwinding, so where NumPy raises, these functions return a value the caller must handle, and the contract says exactly when.
- **No broadcasting between arrays yet**, only array-with-scalar. Shapes must match exactly.
- **Loops live in small helpers over slices,** so each loop's invariant talks about plain lists.

## Roadmap

1. Run the prover and close every goal.
2. Full NumPy broadcasting, with its shape rule as a spec.
3. `f64` arrays, with error bounds for `sum` and `dot` in the contracts.
4. Strided views, for `transpose` and slicing without copies.
5. Axis reductions: `sum(axis=0)`, `argmax`, `cumsum`.
6. Faster `matmul` (blocking, SIMD), proved equal to the simple one.

Contributions are welcome, especially proofs. Open an issue first for anything large.

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
