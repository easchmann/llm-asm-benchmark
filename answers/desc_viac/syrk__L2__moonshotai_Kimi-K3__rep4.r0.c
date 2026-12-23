void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        double *Ci = C + i * n;
        const double *Ai = A + i * m;
        /* Update only the lower triangle: columns j = 0 .. i */
        for (long j = 0; j <= i; j++) {
            const double *Aj = A + j * m;
            double sum = 0.0;
            /* sum = dot product of row i of A with row j of A */
            for (long k = 0; k < m; k++) {
                sum += Ai[k] * Aj[k];
            }
            Ci[j] = alpha * sum + beta * Ci[j];
        }
    }
}
