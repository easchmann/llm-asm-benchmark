/* trmm.c
 *
 * Computes B <- alpha * (L^T * B), where L is the unit lower triangular
 * part of A (element (k, i) used only when k > i, diagonal taken as 1).
 * A is m x m, B is m x n, both row-major.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* The spec guarantees A and B do not overlap. */
    const double * restrict Ar = A;
    double * restrict Br = B;

    /* Tile height so that a panel of T rows of B (T * n * 8 bytes)
     * stays resident in cache while it is being updated. */
    long T = 8192 / n;
    if (T < 8)  T = 8;
    if (T > 256) T = 256;

    for (long i0 = 0; i0 < m; i0 += T) {
        long i1 = i0 + T;
        if (i1 > m) i1 = m;

        /*
         * Compute, for every row i in the tile [i0, i1):
         *   B[i][j] += sum_{k > i} A[k][i] * B[k][j]      (before alpha)
         *
         * We iterate over the source rows k in increasing order and fan
         * each source row out to all destination rows i in the tile with
         * i < k.  Because destination rows are modified in increasing
         * order and row k is only read while k is the outer index (before
         * it is ever written, which happens at outer index k itself, or
         * in a later tile), every read of B[k][:] below sees the original
         * value of that row -- exactly what the definition requires.
         */
        for (long k = i0; k < m; k++) {
            const double * restrict Bk = Br + k * n;
            const double *Ak = Ar + k * m + i0;  /* A[k][i0], contiguous in i */
            long iend = (k < i1) ? k : i1;

            for (long i = i0; i < iend; i++) {
                double a = Ak[i - i0];           /* A[k][i] */
                double * restrict Bi = Br + i * n;

                /* axpy over one row of B; unit stride, auto-vectorizable */
                for (long j = 0; j < n; j++)
                    Bi[j] += a * Bk[j];
            }
        }

        /* All contributions to the tile's rows have been accumulated with
         * the original values of those rows, so scale by alpha now. */
        for (long i = i0; i < i1; i++) {
            double * restrict Bi = Br + i * n;
            for (long j = 0; j < n; j++)
                Bi[j] *= alpha;
        }
    }
}
