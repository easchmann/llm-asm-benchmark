/* scal - scale a vector by a scalar in place:  x := a * x
 *
 * Signature (exact):
 *     void scal(long n, double a, double *x);
 *
 * Memory layout:
 *     x points to an array of n consecutive doubles.
 *     x is read and written; the update happens in place.
 *     n >= 1 (the function is also defined for n <= 0 as a no-op).
 *
 * Build:  gcc -std=c11 -O3 -c scal.c
 */

void scal(long n, double a, double *restrict x)
{
    long i;
    long n4;

    /* Defensive: nothing to do for a non-positive length. */
    if (n <= 0 || x == 0) {
        return;
    }

    /* Main loop: four independent element updates per iteration.
     * The elements are mutually independent, so this manual
     * unrolling cannot change the floating-point results, and it
     * exposes more straight-line work to the optimizer/autovectorizer.
     */
    n4 = n & ~3L;

    for (i = 0; i < n4; i += 4) {
        double x0 = x[i + 0];
        double x1 = x[i + 1];
        double x2 = x[i + 2];
        double x3 = x[i + 3];

        x[i + 0] = a * x0;
        x[i + 1] = a * x1;
        x[i + 2] = a * x2;
        x[i + 3] = a * x3;
    }

    /* Tail: the remaining 0..3 elements. */
    for (; i < n; ++i) {
        x[i] = a * x[i];
    }
}
