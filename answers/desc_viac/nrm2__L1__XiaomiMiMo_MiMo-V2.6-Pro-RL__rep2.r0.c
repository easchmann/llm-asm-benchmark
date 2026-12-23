/* nrm2: Euclidean (L2) norm of a vector, sqrt(sum_i x[i]*x[i]).
 *
 * Plain C11, no SIMD/inline asm, only <math.h> used. */

#include <math.h>

double nrm2(long n, const double *x)
{
    double s = 0.0;
    long i;

    /* Accumulate the squares in index order, exactly as specified:
     *   s <- s + x[i] * x[i],  s starts at 0,
     * then return sqrt(s).
     * A single accumulator keeps the rounding order identical to the
     * definition above (no reassociation or pairwise summation). */
    for (i = 0; i < n; i++) {
        double v = x[i];
        s += v * v;
    }

    return sqrt(s);
}
