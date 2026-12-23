void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        const double *Bi = B + i * n;
        double s = 0.0;  /* dot product of row i of A with x */
        double t = 0.0;  /* dot product of row i of B with x */
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            s += Ai[j] * xj;
            t += Bi[j] * xj;
        }
        tmp[i] = s;
        y[i] = alpha * s + beta * t;
    }
}
