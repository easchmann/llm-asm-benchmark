#include <stddef.h>

/*
 * B := alpha * A^T * B
 *
 * A is m x m unit lower triangular stored row-major (the diagonal is
 * implicitly 1 and the stored values on/above it are ignored).
 * B is m x n stored row-major, overwritten in place.
 *
 * Since A is unit lower triangular, (A^T)(i,k) = A(k,i) is nonzero only
 * for k >= i (with the k == i entry equal to 1). Hence
 *
 *   B_new[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A(k,i) * B[k][j] ).
 *
 * Because row i only reads rows k > i of B, which have not been updated
 * yet, the computation can be done in place row by row.
 */
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; i++) {
        double *Bi = B + (size_t)i * (size_t)n;

        /* Accumulate contributions from the strictly-lower part of A^T:
         * for each k > i, add A(k,i) * B[k][:] into B[i][:].
         * Rows k > i still hold their original (unscaled) values here. */
        for (long k = i + 1; k < m; k++) {
            double aik = A[(size_t)k * (size_t)m + (size_t)i];
            const double *Bk = B + (size_t)k * (size_t)n;
            for (long j = 0; j < n; j++) {
                Bi[j] += aik * Bk[j];
            }
        }

        /* Include the implicit unit diagonal of A (contribution 1 * B[i][j],
         * already present in Bi) and apply the scaling factor alpha. */
        for (long j = 0; j < n; j++) {
            Bi[j] *= alpha;
        }
    }
}
