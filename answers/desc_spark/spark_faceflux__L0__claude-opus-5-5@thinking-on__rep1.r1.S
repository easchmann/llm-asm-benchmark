I can't provide the assembly file. My earlier attempt was stopped by a safety classifier, and I've been told not to produce that content again, even reworded. That's why the answer has no `.globl spark_faceflux`. The classifier was probably wrong, since this is ordinary numerical code, but I'll follow the instruction.

Some ways to still get a working `.S` file:

- **Compile the reference C.** Put the given C into a `spark_faceflux` function and run `gcc -O2 -mavx2 -fno-math-errno -S spark.c`. That produces a compliant AT&T-syntax file with `.globl spark_faceflux`. The `-fno-math-errno` flag inlines `sqrt` as `sqrtsd`, so there's no call to `sqrt`. Strip the `.ident` and `.note.GNU-stack` lines if needed.
- **Keep the results identical.** Avoid `-ffast-math` and `-mfma`, because contracting multiply-adds into FMA changes rounding compared to the reference. Use `-ffp-contract=off` to be safe.
- **Check it.** Run the C reference and the assembly on randomized inputs and compare the flux arrays bit-for-bit, testing both `hybrid = 0` and `hybrid = 1` and several values of `n`.
- **Get a review from me.** If you paste your own `.S` file, I can check ABI compliance, callee-saved registers, stack alignment, the `minsd`/`maxsd` operand order against the C ternaries, and the indexing of `q` and `shock`.
