/*
 * dot.c
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Dot product of two length-n IEEE-754 double precision vectors.
 *
 * Semantics (identical to the reference loop, including rounding order):
 *
 *     double s = 0.0;
 *     for (long i = 0; i < n; i++)
 *         s += x[i] * y[i];
 *     return s;
 *
 * Each product is rounded to double once, then added to the running sum,
 * which is rounded after every single addition.  The accumulation is
 * strictly left to right, so the result is bit-for-bit identical to the
 * reference implementation for every input (including the input where the
 * sums would differ if the additions were reassociated).
 *
 * Preconditions:
 *   - n >= 1 (the loop also behaves correctly for n == 0).
 *   - x and y point to at least n readable doubles.
 *   - x and y are not assumed to be distinct; they may alias or even be
 *     equal, so no 'restrict' qualification is used.
 *
 * Restrictions observed: plain C11, no inline assembly, no SIMD intrinsics,
 * no headers needed at all.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i = 0;

    /* Single accumulator: the product/sum order is exactly the reference
     * order, so no reassociation, no fused-changing reordering, and the
     * returned value is reproducible. */
    for (; i < n; ++i)
        s += x[i] * y[i];

    return s;
}
