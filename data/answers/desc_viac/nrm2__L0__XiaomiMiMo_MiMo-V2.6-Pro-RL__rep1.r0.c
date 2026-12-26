/* nrm2: Euclidean norm  sqrt( sum_i x[i]*x[i] ).
 *
 * The summation is done with several independent accumulator streams so that
 * the floating-point add chains do not serialise; the partial sums are then
 * combined pairwise to keep the rounding error well behaved.  Only plain C11,
 * no intrinsics, no inline assembly.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    long i = 0;

    /* Main loop: 8 elements per iteration, 8 independent sum streams.
       The limits are computed as n - (n & mask) to avoid overflow. */
    const long n8 = n - (n & 7L);
    for (; i < n8; i += 8) {
        const double a0 = x[i + 0];
        const double a1 = x[i + 1];
        const double a2 = x[i + 2];
        const double a3 = x[i + 3];
        const double a4 = x[i + 4];
        const double a5 = x[i + 5];
        const double a6 = x[i + 6];
        const double a7 = x[i + 7];

        s0 += a0 * a0;
        s1 += a1 * a1;
        s2 += a2 * a2;
        s3 += a3 * a3;
        s4 += a4 * a4;
        s5 += a5 * a5;
        s6 += a6 * a6;
        s7 += a7 * a7;
    }

    /* Second pass: 4 elements at a time. */
    const long n4 = n - (n & 3L);
    for (; i < n4; i += 4) {
        const double a0 = x[i + 0];
        const double a1 = x[i + 1];
        const double a2 = x[i + 2];
        const double a3 = x[i + 3];

        s0 += a0 * a0;
        s1 += a1 * a1;
        s2 += a2 * a2;
        s3 += a3 * a3;
    }

    /* Remaining 0..3 elements. */
    for (; i < n; ++i) {
        const double a = x[i];
        s0 += a * a;
    }

    /* Pairwise reduction of the partial sums. */
    return sqrt(((s0 + s1) + (s2 + s3)) + ((s4 + s5) + (s6 + s7)));
}
