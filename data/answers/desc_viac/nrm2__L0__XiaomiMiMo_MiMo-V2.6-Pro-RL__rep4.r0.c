/*
 * nrm2 -- Euclidean (L2) norm of a real vector:
 *
 *     sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * The result is produced exactly as specified: the running sum of squares is
 * built with standard IEEE-754 double precision additions in increasing index
 * order starting from 0.0, and the square root of that sum is returned.  Plain
 * `double` arithmetic is used throughout (no extended precision, no fused
 * contraction beyond what the compiler is allowed to do to the very expression
 * written below, no reordering of the accumulation), so the evaluation order of
 * the sum-of-squares is the reference one in every case, including the cases in
 * which a square overflows to +inf or a square underflows to zero.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; i++)
        s += x[i] * x[i];

    return sqrt(s);
}
