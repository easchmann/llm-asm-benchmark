/* nrm2: Euclidean (L2) norm of a vector, computed with scaling so that it
 * neither overflows nor underflows prematurely for extreme magnitudes.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    /*
     * Scaled sum of squares ("Blue's algorithm", the DLASSQ scheme):
     * we keep the running total in the form scale^2 * ssq, where
     * ssq = sum_i (x[i]/scale)^2 and every term added to ssq lies in [0, 1].
     * Hence ssq can only grow up to n, while scale tracks the largest |x[i]|
     * seen so far.  The final result is scale * sqrt(ssq).
     */
    double scale = 0.0;   /* running maximum of |x[i]| (0 if all zeros so far) */
    double ssq   = 0.0;   /* sum of (x[i]/scale)^2                              */

    for (long i = 0; i < n; i++) {
        double v = x[i];

        if (v == 0.0) {
            continue;                 /* zeros contribute nothing             */
        }
        if (v < 0.0) {
            v = -v;                   /* |x[i]| without needing <math.h> fabs */
        }

        if (scale < v) {              /* new magnitude is bigger than so far  */
            double r = scale / v;     /* old values relative to the new scale */
            ssq = 1.0 + ssq * r * r;  /* rescale the running sum              */
            scale = v;
        } else {                      /* 0 < v <= scale  =>  0 <= r <= 1      */
            double r = v / scale;
            ssq += r * r;
        }
    }

    /* All elements were zero -> return +0.0; otherwise scale * sqrt(ssq). */
    return scale * sqrt(ssq);
}
