/*
 * prefix_sum.c
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for i = 0 .. n-1
 *
 * Plain C11, no headers, no intrinsics, no inline asm.
 *
 * Performance notes:
 *  - The pointers are copied into local `restrict` objects; the caller
 *    guarantees that `a` and `out` do not overlap, so the compiler may keep
 *    all loads in registers across the stores.
 *  - The main loop handles 4 elements at a time and groups the additions in a
 *    shallow tree (p1 = x0+x1, p2 = x2+x3).  This shortens the loop-carried
 *    dependency from 4 additions to 2 while still writing every output exactly
 *    once and loading every input exactly once.  Regrouping is harmless here:
 *    two's-complement (mod 2^64) addition is associative, so every element of
 *    `out` gets the same bit pattern as the naive serial definition.
 *  - A scalar tail loop handles the remaining 0..3 elements.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const long *restrict pa = a;
    long *restrict po = out;

    long s = 0;
    long i = 0;

    /* Main loop: 4 elements per iteration. */
    for (; n - i >= 4; i += 4) {
        long x0 = pa[i];
        long x1 = pa[i + 1];
        long x2 = pa[i + 2];
        long x3 = pa[i + 3];

        /* Level-1 partial sums, independent of s. */
        long p1 = x0 + x1;
        long p2 = x2 + x3;

        long y0 = s + x0;          /* a[0..i]             */
        long y1 = s + p1;          /* a[0..i+1]           */
        long y2 = y1 + x2;         /* a[0..i+2]           */
        long y3 = y1 + p2;         /* a[0..i+3]           */

        po[i]     = y0;
        po[i + 1] = y1;
        po[i + 2] = y2;
        po[i + 3] = y3;

        s = y3;
    }

    /* Tail: 0..3 elements left. */
    for (; i < n; ++i) {
        s += pa[i];
        po[i] = s;
    }
}
