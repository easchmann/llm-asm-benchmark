void gemm(long ni, long nj, long nk, double alpha, double beta,
          double *C, const double *A, const double *B)
{
    /* The caller guarantees that the three arrays do not overlap. */
    double *restrict c = C;
    const double *restrict a = A;
    const double *restrict b = B;

    /* Scale C by beta first. */
    for (long i = 0; i < ni; ++i) {
        double *crow = c + i * nj;

        if (beta == 0.0) {
            for (long j = 0; j < nj; ++j)
                crow[j] = 0.0;
        } else if (beta != 1.0) {
            for (long j = 0; j < nj; ++j)
                crow[j] *= beta;
        }
    }

    if (alpha == 0.0)
        return;

    /*
     * Cache-blocked i-k-j multiplication.  The innermost loop traverses
     * contiguous portions of a B row and a C row, and is vectorizable.
     */
    for (long i0 = 0; i0 < ni; i0 += 64) {
        const long i1 = (ni - i0 < 64) ? ni : i0 + 64;

        for (long k0 = 0; k0 < nk; k0 += 64) {
            const long k1 = (nk - k0 < 64) ? nk : k0 + 64;

            for (long j0 = 0; j0 < nj; j0 += 256) {
                const long j1 = (nj - j0 < 256) ? nj : j0 + 256;

                for (long i = i0; i < i1; ++i) {
                    double *crow = c + i * nj;
                    const double *arow = a + i * nk;

                    for (long k = k0; k < k1; ++k) {
                        const double av = alpha * arow[k];
                        const double *brow = b + k * nj;

                        for (long j = j0; j < j1; ++j)
                            crow[j] += av * brow[j];
                    }
                }
            }
        }
    }
}
