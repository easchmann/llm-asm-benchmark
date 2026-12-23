/*
 * prefix_sum.c
 *
 *   s <- 0
 *   for i = 0 .. n-1:
 *       s <- s + a[i]
 *       out[i] <- s
 *
 * Plain C11; no headers are needed.
 *
 * Notes:
 *  - `a` and `out` are known not to overlap, so the pointers are made
 *    `restrict`-qualified; this lets the compiler hoist the loads above
 *    the stores and use scaled addressing for both arrays.
 *  - The running sum is accumulated in `unsigned long`, whose arithmetic
 *    is guaranteed to wrap modulo 2^64.  The bitwise results are the same
 *    as the ones produced by ordinary 64-bit wrapping addition (the
 *    conversion back to `long` is the plain bitwise one that gcc performs
 *    on x86-64), and the additions are still done strictly in index order,
 *    so every `out[i]` is the exact cumulative sum of `a[0..i]`.
 *  - The main loop processes 8 elements per iteration.  The updates of `s`
 *    necessarily form one serial chain, but the trip count update, the
 *    comparison and the branch are amortised over 8 elements, keeping the
 *    loop close to one element per cycle (i.e. one load + one store +
 *    one add per cycle) instead of paying for the loop bookkeeping on
 *    every element.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const long * restrict pa = a;
    long * restrict po = out;
    unsigned long s = 0;
    long i = 0;

    /* Body: 8 elements per iteration (bounds are safe: when the test
       i <= n - 8 holds, i+7 <= n-1, and i += 8 keeps i <= n). */
    while (i <= n - 8) {
        s += (unsigned long)pa[i];
        po[i] = (long)s;

        s += (unsigned long)pa[i + 1];
        po[i + 1] = (long)s;

        s += (unsigned long)pa[i + 2];
        po[i + 2] = (long)s;

        s += (unsigned long)pa[i + 3];
        po[i + 3] = (long)s;

        s += (unsigned long)pa[i + 4];
        po[i + 4] = (long)s;

        s += (unsigned long)pa[i + 5];
        po[i + 5] = (long)s;

        s += (unsigned long)pa[i + 6];
        po[i + 6] = (long)s;

        s += (unsigned long)pa[i + 7];
        po[i + 7] = (long)s;

        i += 8;
    }

    /* Tail: fewer than 8 elements remain (handles n < 8 as well). */
    while (i != n) {
        s += (unsigned long)pa[i];
        po[i] = (long)s;
        i += 1;
    }
}
