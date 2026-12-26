/*
 * gemm:  C = alpha * A * B + beta * C
 *
 * A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
 * The arrays do not overlap.
 *
 * Loop structure: i-k-j with blocking over the j (columns of B/C)
 * and k (depth) dimensions.  The innermost loop walks a contiguous
 * strip of a B row and a C row, which is cache friendly and lets
 * the compiler vectorize without intrinsics.
 */

void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The arrays are known not to overlap, so local restrict
       pointers give the compiler aliasing information. */
    double *restrict Cr = C;
    const double *restrict Ar = A;
    const double *restrict Br = B;

    const long BJ = 128; /* column block size */
    const long BK = 64;  /* inner-dimension block size */

    /* First scale C by beta (or zero it when beta == 0). */
    if (beta == 0.0) {
        for (long i = 0; i < ni; ++i) {
            double *ci = Cr + i * nj;
            for (long j = 0; j < nj; ++j)
                ci[j] = 0.0;
        }
    } else {
        for (long i = 0; i < ni; ++i) {
            double *ci = Cr + i * nj;
            for (long j = 0; j < nj; ++j)
                ci[j] *= beta;
        }
    }

    /* Accumulate alpha * A * B into C. */
    for (long jj = 0; jj < nj; jj += BJ) {
        const long jend = (jj + BJ < nj) ? jj + BJ : nj;
        for (long kk = 0; kk < nk; kk += BK) {
            const long kend = (kk + BK < nk) ? kk + BK : nk;
            for (long i = 0; i < ni; ++i) {
                double *restrict ci = Cr + i * nj;
                const double *restrict ai = Ar + i * nk;
                for (long k = kk; k < kend; ++k) {
                    const double a = alpha * ai[k];
                    const double *restrict bk = Br + k * nj;
                    for (long j = jj; j < jend; ++j)
                        ci[j] += a * bk[j];
                }
            }
        }
    }
}
