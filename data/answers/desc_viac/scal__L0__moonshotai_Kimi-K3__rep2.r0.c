void scal(long n, double a, double *x)
{
    double *restrict xr = x;

    for (long i = 0; i < n; i++)
        xr[i] = a * xr[i];
}
