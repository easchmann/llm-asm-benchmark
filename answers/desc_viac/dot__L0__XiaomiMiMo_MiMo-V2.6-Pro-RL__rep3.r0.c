/*
 * dot.c
 *
 * Computes the scalar (dot) product of two double-precision vectors:
 *
 *     s = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * The plain C11 implementation below performs a single left-to-right
 * accumulation in IEEE-754 double precision, which reproduces exactly the
 * reference semantics given in the specification of the function
 * (sequential accumulation starting from 0.0), including its rounding
 * behaviour for any input, finite or not.
 *
 * Notes:
 *   - n is a runtime argument and is at least 1; no size assumptions.
 *   - x and y may alias or overlap; reads only, so this is safe.
 *   - No library code is needed at all (in particular no <math.h>).
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; i++)
        s += x[i] * y[i];

    return s;
}
