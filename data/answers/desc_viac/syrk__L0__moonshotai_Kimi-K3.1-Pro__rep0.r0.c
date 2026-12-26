void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* For small matrices, avoid the packing overhead. */
    if (n < 16) {
        for (long i = 0; i < n; ++i) {
            const double *ai = A + i * m;
            double *ci = C + i * n;

            for (long j = 0; j <= i; ++j) {
                const double *aj = A + j * m;
                double value = ci[j] * beta;

                for (long k = 0; k < m; ++k)
                    value += alpha * ai[k] * aj[k];

                ci[j] = value;
            }
        }
        return;
    }

    /*
     * Pack panels of A in transposed form.  This makes the innermost
     * update contiguous in both C and the packed panel, allowing gcc to
     * vectorize it without changing the accumulation order for any element.
     */
    enum { J_BLOCK = 32, K_BLOCK = 64 };
    double packed[J_BLOCK * K_BLOCK];

    for (long jj = 0; jj < n; jj += J_BLOCK) {
        long columns = n - jj;
        if (columns > J_BLOCK)
            columns = J_BLOCK;

        for (long kk = 0; kk < m; kk += K_BLOCK) {
            long depth = m - kk;
            if (depth > K_BLOCK)
                depth = K_BLOCK;

            for (long k = 0; k < depth; ++k) {
                double *dst = packed + k * J_BLOCK;

                for (long j = 0; j < columns; ++j)
                    dst[j] = A[(jj + j) * m + kk + k];
            }

            for (long i = jj; i < n; ++i) {
                long width = i - jj + 1;
                if (width > columns)
                    width = columns;

                const double *ai = A + i * m + kk;
                double *restrict ci = C + i * n + jj;

                if (kk == 0) {
                    for (long j = 0; j < width; ++j)
                        ci[j] *= beta;
                }

                for (long k = 0; k < depth; ++k) {
                    const double aik = alpha * ai[k];
                    const double *restrict bp = packed + k * J_BLOCK;

                    for (long j = 0; j < width; ++j)
                        ci[j] += aik * bp[j];
                }
            }
        }
    }
}
