/* dot.c
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Computes sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Plain C11: no intrinsics, no inline assembly, no extra headers.
 */

double dot(long n, const double *x, const double *y)
{
    /* Restrict-qualified local copies: both ranges are only read, so this
       is safe for any caller while letting the compiler assume no aliasing
       between the two input arrays. */
    const double * restrict px = x;
    const double * restrict py = y;

    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0,
           s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;

    long i = 0;

    /* Eight independent accumulators: the products of eight consecutive
       elements feed eight separate add chains, so the floating-point add
       latency is not on the critical path of the next iteration (and the
       body is a clean, auto-vectorisable form). */
    for (; i + 7 < n; i += 8) {
        s0 += px[i + 0] * py[i + 0];
        s1 += px[i + 1] * py[i + 1];
        s2 += px[i + 2] * py[i + 2];
        s3 += px[i + 3] * py[i + 3];
        s4 += px[i + 4] * py[i + 4];
        s5 += px[i + 5] * py[i + 5];
        s6 += px[i + 6] * py[i + 6];
        s7 += px[i + 7] * py[i + 7];
    }

    /* Remaining 0..7 elements. */
    for (; i < n; ++i)
        s0 += px[i] * py[i];

    /* Balanced pairwise reduction of the partial sums. */
    return (s0 + s1) + (s2 + s3) + ((s4 + s5) + (s6 + s7));
}
