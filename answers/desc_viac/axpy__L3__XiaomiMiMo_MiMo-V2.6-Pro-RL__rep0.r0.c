void axpy(long n, double a, const double *x, double *y)
{
    long i;

    /* y[i] = a * x[i] + y[i] for i = 0 .. n-1 */
    for (i = 0; i < n; i++) {
        y[i] = y[i] + a * x[i];
    }
}
