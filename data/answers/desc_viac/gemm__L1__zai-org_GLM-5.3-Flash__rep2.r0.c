/* gemm: C <- beta*C + alpha * A * B
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 * Computation is organized row-by-row of C:
 *   - scale row i of C by beta
 *   - for each k, add alpha * A[i][k] * (row k of B) to row i of C
 * This keeps the innermost loop a dense axpy over a contiguous row of C,
 * which gcc can auto-vectorize well.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The arrays are guaranteed non-overlapping, so restricted local
       aliases let the compiler optimize without breaking the required
       signature. */
    double * restrict Cr = C;
    const double * restrict Ar = A;
    const double * restrict Br = B;

    const long nj_l = nj;
    const long nk_l = nk;

    for (long i = 0; i < ni; i++) {
        double * restrict Crow = Cr + (unsigned long)i * (unsigned long)nj_l;
        const double * restrict Arow = Ar + (unsigned long)i * (unsigned long)nk_l;

        /* Scale the row of C by beta. */
        if (beta == 1.0) {
            /* nothing to do */
        } else if (beta == 0.0) {
            for (long j = 0; j < nj_l; j++)
                Crow[j] = 0.0;
        } else {
            for (long j = 0; j < nj_l; j++)
                Crow[j] *= beta;
        }

        /* Accumulate the row: Crow += alpha * A[i][k] * Brow(k). */
        const double a = alpha;
        for (long k = 0; k < nk_l; k++) {
            const double aik = a * Arow[k];
            if (aik != 0.0) {
                const double * restrict Brow = Br + (unsigned long)k * (unsigned long)nj_l;
                for (long j = 0; j < nj_l; j++)
                    Crow[j] += aik * Brow[j];
            }
        }
    }
}
