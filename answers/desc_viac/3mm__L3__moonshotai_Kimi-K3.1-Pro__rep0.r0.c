static void matmul(long rows, long inner, long cols,
                   double *restrict out,
                   const double *restrict left,
                   const double *restrict right)
{
    enum { BLOCK_I = 32, BLOCK_K = 64, BLOCK_J = 128 };

    for (long ii = 0; ii < rows; ii += BLOCK_I) {
        long i_end = ii + BLOCK_I;
        if (i_end > rows)
            i_end = rows;

        for (long jj = 0; jj < cols; jj += BLOCK_J) {
            long j_end = jj + BLOCK_J;
            if (j_end > cols)
                j_end = cols;

            for (long i = ii; i < i_end; ++i) {
                double *out_row = out + i * cols;
                for (long j = jj; j < j_end; ++j)
                    out_row[j] = 0.0;
            }

            for (long kk = 0; kk < inner; kk += BLOCK_K) {
                long k_end = kk + BLOCK_K;
                if (k_end > inner)
                    k_end = inner;

                for (long i = ii; i < i_end; ++i) {
                    const double *left_row = left + i * inner;
                    double *out_row = out + i * cols;

                    for (long k = kk; k < k_end; ++k) {
                        const double a = left_row[k];
                        const double *right_row = right + k * cols;

                        for (long j = jj; j < j_end; ++j)
                            out_row[j] += a * right_row[j];
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    matmul(ni, nk, nj, E, A, B);
    matmul(nj, nm, nl, F, C, D);
    matmul(ni, nj, nl, G, E, F);
}
