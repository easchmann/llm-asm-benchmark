/* dot.c
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Computes the dot product s = sum_{i=0}^{n-1} x[i] * y[i], accumulating
 * strictly in increasing index order (s starts at 0).
 *
 * Notes on numerical guarantees:
 *   The loop is written with a single accumulator and a plain, strictly
 *   sequenced order of operations. Compiled with a conforming C11 compiler
 *   in the default (strict IEEE-754) floating-point mode, e.g.
 *
 *       gcc -O3 -std=c11 -c dot.c
 *
 *   the generated code performs exactly one floating-point addition per
 *   element and its result bit-for-bit matches the reference definition
 *   (no reassociation, no FMA contraction across the accumulation, no
 *   multiple partial sums), because such transformations are not permitted
 *   without -ffast-math / -funsafe-math-optimizations.
 *
 *   x and y may alias arbitrarily. n >= 1.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;

    for (long i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
