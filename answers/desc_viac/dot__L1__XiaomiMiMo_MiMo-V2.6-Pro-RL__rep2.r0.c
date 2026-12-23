/*
 * dot - dot product of two double vectors
 *
 * Returns sum_{i=0}^{n-1} x[i] * y[i], accumulated in increasing index
 * order with a single double accumulator (starting at 0.0), exactly as
 * specified.
 *
 * url: dot
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    /* n >= 1 is guaranteed, but the loop is written to be safe for n <= 0 too. */
    for (i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
