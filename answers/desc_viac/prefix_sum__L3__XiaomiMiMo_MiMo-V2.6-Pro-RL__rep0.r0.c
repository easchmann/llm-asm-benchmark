/* prefix_sum.c
 *
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Computes the inclusive running sum:
 *
 *     out[i] == a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * Plain C11, self-contained.  a and out hold n elements of type long
 * (64-bit signed), they never overlap, out is write-only, and n >= 1.
 * No external headers or library calls are used.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long i = 0;
    long s = 0;

    /* Main loop: 8 elements per iteration.
       All eight inputs are read first so the loads can be pipelined,
       then the eight partial sums are formed along the single
       accumulator chain and finally stored.  Unrolling removes most of
       the loop overhead and lets the compiler schedule loads/stores
       away from the dependent adds. */
    if (n >= 8) {
        for (i = 0; i <= n - 8; i += 8) {
            long x0 = a[i + 0];
            long x1 = a[i + 1];
            long x2 = a[i + 2];
            long x3 = a[i + 3];
            long x4 = a[i + 4];
            long x5 = a[i + 5];
            long x6 = a[i + 6];
            long x7 = a[i + 7];

            long t0 = s  + x0;
            long t1 = t0 + x1;
            long t2 = t1 + x2;
            long t3 = t2 + x3;
            long t4 = t3 + x4;
            long t5 = t4 + x5;
            long t6 = t5 + x6;
            long t7 = t6 + x7;

            out[i + 0] = t0;
            out[i + 1] = t1;
            out[i + 2] = t2;
            out[i + 3] = t3;
            out[i + 4] = t4;
            out[i + 5] = t5;
            out[i + 6] = t6;
            out[i + 7] = t7;

            s = t7;
        }
    }

    /* Tail: at most 7 elements. */
    for (; i < n; ++i) {
        s = s + a[i];
        out[i] = s;
    }
}
