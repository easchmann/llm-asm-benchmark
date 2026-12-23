/* trmm: B <- alpha * (B + L * B), where L is the strictly lower triangular
   part of the unit lower triangular matrix A (diagonal of A assumed 1). */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double * restrict Bi = B + (long)i * n;

        /* Accumulate sum over k > i of A[k][i] * B[k][j] into row i.
           Rows k > i have not been updated yet (we proceed in increasing
           row order), so we are reading the original B values, as required. */
        for (long k = i + 1; k < m; k++) {
            const double aik = A[(long)k * m + i];
            if (aik == 0.0) {
                continue;
            }
            const double * restrict Bk = B + (long)k * n;
            for (long j = 0; j < n; j++) {
                Bi[j] += aik * Bk[j];
            }
        }

        /* Scale row i by alpha. */
        if (alpha != 1.0) {
            for (long j = 0; j < n; j++) {
                Bi[j] *= alpha;
            }
        }
    }
}
