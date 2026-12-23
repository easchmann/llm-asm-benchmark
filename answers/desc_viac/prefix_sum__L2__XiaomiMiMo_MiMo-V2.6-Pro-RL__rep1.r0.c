/*
 * prefix_sum: out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * Accumulation is done in unsigned long so that the arithmetic is fully
 * defined (modulo 2^64) even if the running total overflows a signed long;
 * the stored results are the same ones gcc/x86-64 would produce for
 * two's-complement wrap-around of the signed sum.
 *
 * Plain C11, no headers required, no inline asm / intrinsics.
 */

void prefix_sum(long n, const long *a, long *out)
{
    unsigned long acc = 0;
    long i = 0;

    /* Main loop: 4 independent additions from the same base so the load,
     * address arithmetic and stores can overlap while the accumulator chain
     * (1-cycle latency) stays the bottleneck.  "n - i >= 4" is used instead
     * of "i + 4 <= n" so that no intermediate value can overflow. */
    while (n - i >= 4) {
        unsigned long s0 = acc + (unsigned long)a[i];
        unsigned long s1 = s0 + (unsigned long)a[i + 1];
        unsigned long s2 = s1 + (unsigned long)a[i + 2];
        unsigned long s3 = s2 + (unsigned long)a[i + 3];

        out[i]     = (long)s0;
        out[i + 1] = (long)s1;
        out[i + 2] = (long)s2;
        out[i + 3] = (long)s3;

        acc = s3;
        i += 4;
    }

    /* Remainder (0..3 elements), handles n == 1 as well. */
    for (; i < n; ++i) {
        acc += (unsigned long)a[i];
        out[i] = (long)acc;
    }
}
