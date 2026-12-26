double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
