/*
 * gemm.c
 *
 *     C <- alpha * A * B + beta * C
 *
 * A is an ni x nk matrix, B is an nk x nj matrix, C is an ni x nj matrix,
 * all stored row major: element (i, j) of a matrix with c columns is at
 * index i*c + j.  C is both input and output (it is updated from its
 * initial values).  The three arrays never overlap.  ni, nj, nk are run
 * time arguments (and at least 1), so nothing is assumed about them.
 *
 * The output is processed in tiles.  For one tile the sums
 *
 *      s[i][j] = sum_k A[i][k] * B[k][j]      (k = 0 ... nk-1, in order)
 *
 * are accumulated in a small scratch array and only then combined with the
 * old contents of C:
 *
 *      C[i][j] = alpha * s[i][j] + beta * C[i][j]
 *
 * which is exactly the value prescribed by C = alpha*A*B + beta*C.
 */

/* Tile dimensions (rows, columns of C handled at once).  They are ordinary
 * integer constants so that the scratch array has a fixed size; tiles at the
 * edges of the matrices are simply clipped to the remaining extent. */
enum { GEMM_TI = 16, GEMM_TJ = 128 };

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    double tile[GEMM_TI * GEMM_TJ];          /* accumulator for one tile */

    for (long ii = 0; ii < ni; ii += GEMM_TI) {

        long iend = ni - ii;
        if (iend > GEMM_TI) iend = GEMM_TI;

        for (long jj = 0; jj < nj; jj += GEMM_TJ) {

            long jend = nj - jj;
            if (jend > GEMM_TJ) jend = GEMM_TJ;

            /* s = 0 */
            {
                const long nelt = iend * jend;
                for (long p = 0; p < nelt; ++p)
                    tile[p] = 0.0;
            }

            /* s[i][j] += A[i][k] * B[k][j]   for k = 0 ... nk-1 */
            for (long k = 0; k < nk; ++k) {
                const double * restrict brow = B + k * nj + jj;

                for (long i = 0; i < iend; ++i) {
                    const double aik = A[(ii + i) * nk + k];
                    double * restrict srow = tile + i * jend;

                    for (long j = 0; j < jend; ++j)
                        srow[j] += aik * brow[j];
                }
            }

            /* C[i][j] = alpha * s[i][j] + beta * C[i][j] */
            for (long i = 0; i < iend; ++i) {
                const double * restrict srow = tile + i * jend;
                double * restrict crow = C + (ii + i) * nj + jj;

                for (long j = 0; j < jend; ++j)
                    crow[j] = alpha * srow[j] + beta * crow[j];
            }
        }
    }
}
