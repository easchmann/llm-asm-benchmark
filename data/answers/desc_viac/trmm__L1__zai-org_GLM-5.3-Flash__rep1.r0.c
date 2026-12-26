/* call-id: 629230 */
/*
 * trmm: B <- alpha * (B + L(A) * B), where A is unit lower triangular
 * (only strict lower part used, accessed as A[k][i] with k > i),
 * stored row-major, B is m x n row-major, overwritten in place.
 *
 * Rows of B are processed in increasing order. Row i only reads rows
 * k > i, which have not been modified yet, so in-place accumulation
 * is safe. The accumulation is reorganized as a sequence of scaled
 * row updates (AXPY-style) for better memory access patterns:
 *
 *   B[i][:] += A[k][i] * B[k][:]   for k = i+1 .. m-1
 *   B[i][:] *= alpha
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    long i, k, j;

    for (i = 0; i < m; i++) {
        double *Bi = B + (size_t)i * (size_t)n;

        /* Accumulate contributions from lower rows: A[k][i] * B[k][:] */
        for (k = i + 1; k < m; k++) {
            double a = A[(size_t)k * (size_t)m + (size_t)i];
            if (a != 0.0) {
                const double *Bk = B + (size_t)k * (size_t)n;
                for (j = 0; j < n; j++) {
                    Bi[j] += a * Bk[j];
                }
            }
        }

        /* Scale the row by alpha */
        if (alpha != 1.0) {
            for (j = 0; j < n; j++) {
                Bi[j] *= alpha;
            }
        }
    }
}
