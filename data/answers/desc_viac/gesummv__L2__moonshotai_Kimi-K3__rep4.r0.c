void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        double sa = 0.0;
        double sb = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            sa += Ai[j] * xj;
            sb += Bi[j] * xj;
        }
        tmp[i] = sa;
        y[i] = alpha * sa + beta * sb;
    }
}
