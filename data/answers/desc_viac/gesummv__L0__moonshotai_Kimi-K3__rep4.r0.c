void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        double t = 0.0;
        double s = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            t = Ai[j] * xj + t;
            s = Bi[j] * xj + s;
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
