void gesummv(long n, double alpha, double beta, const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        double sumA = 0.0;
        double sumB = 0.0;
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        for (long j = 0; j < n; ++j) {
            sumA += Ai[j] * x[j];
            sumB += Bi[j] * x[j];
        }
        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
