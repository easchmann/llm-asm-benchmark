void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *Ai = A + i * m;   /* A has m columns: row i starts at i*m */
        double *Ci = C + i * n;         /* C has n columns: row i starts at i*n */

        for (long j = 0; j <= i; ++j) { /* lower triangle including diagonal */
            const double *Aj = A + j * m;
            double sum = 0.0;

            for (long k = 0; k < m; ++k)
                sum += Ai[k] * Aj[k];   /* dot product of A rows i and j */

            Ci[j] = alpha * sum + beta * Ci[j];
        }
    }
}
