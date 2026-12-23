/* syrk: C = beta*C + alpha*A*A^T, lower triangle only (j <= i) */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    if (n <= 0 || m <= 0)
        return;

    for (long i = 0; i < n; ++i) {
        const double *restrict Ai = A + (size_t)i * (size_t)m;
        double *restrict Ci = C + (size_t)i * (size_t)n;

        /* Scale the existing part of row i (columns 0..i). */
        for (long j = 0; j <= i; ++j)
            Ci[j] *= beta;

        /* Add alpha * (row i of A) . (row j of A) for j <= i. */
        for (long j = 0; j <= i; ++j) {
            const double *restrict Aj = A + (size_t)j * (size_t)m;
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
            long k = 0;

            /* Unrolled by 4 with separate accumulators; handles any m. */
            for (; k + 4 <= m; k += 4) {
                s0 += Ai[k]     * Aj[k];
                s1 += Ai[k + 1] * Aj[k + 1];
                s2 += Ai[k + 2] * Aj[k + 2];
                s3 += Ai[k + 3] * Aj[k + 3];
            }
            for (; k < m; ++k)
                s0 += Ai[k] * Aj[k];

            Ci[j] += alpha * (s0 + s1 + s2 + s3);
        }
    }
}
