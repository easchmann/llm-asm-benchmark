/*
 * syrk: symmetric rank-k update.
 *
 * Computes C = alpha * A * A^T + beta * C on the lower triangle
 * (including the diagonal) of the n x n row-major matrix C.
 * A is an n x m row-major matrix. Entries above the diagonal of C
 * are left unchanged.
 */
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* C and A are guaranteed not to overlap; restrict lets the
       compiler keep values in registers and auto-vectorize. */
    double *restrict c = C;
    const double *restrict a = A;

    for (long i = 0; i < n; ++i) {
        const double *ai = a + i * m;   /* row i of A */
        double *ci = c + i * n;         /* row i of C */

        for (long j = 0; j <= i; ++j) {
            const double *aj = a + j * m; /* row j of A */

            /* dot product of row i and row j of A: (A * A^T)(i, j) */
            double sum = 0.0;
            for (long k = 0; k < m; ++k)
                sum += ai[k] * aj[k];

            ci[j] = alpha * sum + beta * ci[j];
        }
    }
}
