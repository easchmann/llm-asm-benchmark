void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *restrict Ai = A + (long)i * n;
        const double *restrict Bi = B + (long)i * n;
        const double *restrict xr = x;
        double t = 0.0;
        double s = 0.0;

        for (long j = 0; j < n; ++j) {
            t += Ai[j] * xr[j];
            s += Bi[j] * xr[j];
        }

        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
