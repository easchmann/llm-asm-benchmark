/*
 * prefix_sum.c
 *
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Inclusive prefix sum:
 *     out[i] = a[0] + a[1] + ... + a[i]     for 0 <= i < n
 *
 * `a` and `out` never overlap, both hold `n` elements of 64-bit signed
 * `long`, `out` is output only, and n >= 1.
 *
 * The running total is accumulated exactly like the reference loop
 * (one value carried across the whole array), so the results are
 * identical; additions are performed with two's complement wrap-around
 * as produced by gcc on x86-64.
 *
 * Performance notes:
 *   - A prefix sum has a genuine loop-carried dependency through `s`, so
 *     it cannot be parallelised across elements; the best we can do is to
 *     keep the arithmetic chain short (one add per element) and let the
 *     memory accesses overlap with it.
 *   - To that end the body is done in chunks of 8: every element of a
 *     chunk is loaded *before* any store of that chunk is performed, so
 *     the loads are issueable in advance (good memory-level parallelism)
 *     while the 8 adds and stores stay in the required order.  Since the
 *     loads already precede the stores in program order, this is correct
 *     even under the aliasing assumptions the compiler has to make.
 *   - The chunk bound is written as `n - i >= 8`, never `i + 8 <= n`, so
 *     that a huge `n` near LONG_MAX cannot overflow the index arithmetic.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    while (n - i >= 8) {
        /* Pull the whole chunk into registers first. */
        const long x0 = a[i + 0];
        const long x1 = a[i + 1];
        const long x2 = a[i + 2];
        const long x3 = a[i + 3];
        const long x4 = a[i + 4];
        const long x5 = a[i + 5];
        const long x6 = a[i + 6];
        const long x7 = a[i + 7];

        /* Accumulate and emit in order. */
        s += x0;
        out[i + 0] = s;
        s += x1;
        out[i + 1] = s;
        s += x2;
        out[i + 2] = s;
        s += x3;
        out[i + 3] = s;
        s += x4;
        out[i + 4] = s;
        s += x5;
        out[i + 5] = s;
        s += x6;
        out[i + 6] = s;
        s += x7;
        out[i + 7] = s;

        i += 8;
    }

    /* Tail: 0..7 remaining elements. */
    for (; i < n; ++i) {
        s += a[i];
        out[i] = s;
    }
}
