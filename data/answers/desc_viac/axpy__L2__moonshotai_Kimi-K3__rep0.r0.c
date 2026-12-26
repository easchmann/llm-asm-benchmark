void axpy(long n, double a, const double *x, double *y)
{
    const double *restrict xv = x;
    double *restrict yv = y;

    for (long i = 0; i < n; ++i) {
        yv[i] = a * xv[i] + yv[i];
    }
}
