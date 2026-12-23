/*
 * prefix_sum - inclusive scan over an array of 64-bit signed integers.
 *
 *     long s = 0;
 *     for (long i = 0; i < n; i++) {
 *         s += a[i];
 *         out[i] = s;
 *     }
 *
 * The scan is a strict serial recurrence (s_{i+1} = s_i + a[i+1}), so
 * nothing within an element's update can be parallelised: exactly one
 * 64-bit load, one 64-bit add and one 64-bit store per element are
 * required.  What *can* be optimised is the bookkeeping around them: the
 * body below is unrolled eight times so that the pointer updates and the
 * loop branch are amortised over eight elements and so that the
 * load/add/store of adjacent elements are sitting in the out-of-order
 * core's window at the same time.
 *
 * Accumulation is done in `unsigned long`: unsigned arithmetic is
 * defined to wrap modulo 2^64 (C11 6.2.5p9), so no signed overflow (UB in
 * the reference) can ever happen.  On gcc/x86-64 the conversion back to
 * `long` is a bit-preserving cast, therefore the produced output is
 * identical to the reference for every possible input.
 *
 * a and out are guaranteed not to overlap, so the two accesses are made
 * through `restrict` pointers, which lets the compiler freely reorder
 * loads and stores.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const long *restrict pa = a;
    long *restrict po = out;
    unsigned long s = 0UL;
    long i;

    /* main loop: 8 elements per iteration */
    for (i = 0; n - i >= 8; i += 8) {

        /* load */
        unsigned long x0 = (unsigned long)pa[0];
        unsigned long x1 = (unsigned long)pa[1];
        unsigned long x2 = (unsigned long)pa[2];
        unsigned long x3 = (unsigned long)pa[3];
        unsigned long x4 = (unsigned long)pa[4];
        unsigned long x5 = (unsigned long)pa[5];
        unsigned long x6 = (unsigned long)pa[6];
        unsigned long x7 = (unsigned long)pa[7];

        /* inclusive scan of the group, seeded with the running sum */
        unsigned long s0 = s + x0;
        unsigned long s1 = s0 + x1;
        unsigned long s2 = s1 + x2;
        unsigned long s3 = s2 + x3;
        unsigned long s4 = s3 + x4;
        unsigned long s5 = s4 + x5;
        unsigned long s6 = s5 + x6;
        unsigned long s7 = s6 + x7;

        /* store */
        po[0] = (long)s0;
        po[1] = (long)s1;
        po[2] = (long)s2;
        po[3] = (long)s3;
        po[4] = (long)s4;
        po[5] = (long)s5;
        po[6] = (long)s6;
        po[7] = (long)s7;

        pa += 8;
        po += 8;
        s = s7;
    }

    /* tail: the remaining 0..7 elements */
    for (; i < n; ++i) {
        s += (unsigned long)*pa++;
        *po++ = (long)s;
    }
}
