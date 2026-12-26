#include <math.h>

/* axpy: y[i] += a * x[i], for i in [0, n).
 *
 * Plain C11 implementation. The `restrict` qualifiers are valid here
 * because x and y are guaranteed not to overlap, and they allow gcc to
 * reorder/vectorize the loop without worrying about aliasing between
 * the load of x and the store to y.
 *
 * No FMA reassociation is needed: each element is an independent
 * y[i] = a * x[i] + y[i], so the straightforward loop is already
 * vectorizable by gcc's auto-vectorizer when optimization is enabled.
 */
void axpy(long n, double a, const double *x, double *y)
{
    double * restrict ry = y;
    const double * restrict rx = x;

    for (long i = 0; i < n; ++i) {
        ry[i] = ry[i] + a * rx[i];
    }
}
