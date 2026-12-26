/* prefix_sum.c
 *
 * void prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * The running total is accumulated in unsigned long so that the arithmetic is
 * well-defined modular two's-complement arithmetic (signed overflow would be
 * UB), and only converted back to long when written out.
 */

void prefix_sum(long n, const long *a, long *out)
{
    unsigned long s = 0;
    long i = 0;

    /* Main loop: unrolled 4x to remove loop overhead and to let the CPU keep
     * several loads in flight over the serial adder chain. */
    for (; i <= n - 4; i += 4) {
        unsigned long x0 = (unsigned long)a[i];
        unsigned long x1 = (unsigned long)a[i + 1];
        unsigned long x2 = (unsigned long)a[i + 2];
        unsigned long x3 = (unsigned long)a[i + 3];

        s += x0;
        out[i] = (long)s;
        s += x1;
        out[i + 1] = (long)s;
        s += x2;
        out[i + 2] = (long)s;
        s += x3;
        out[i + 3] = (long)s;
    }

    /* Tail: 0 to 3 remaining elements. */
    for (; i < n; ++i) {
        s += (unsigned long)a[i];
        out[i] = (long)s;
    }
}
