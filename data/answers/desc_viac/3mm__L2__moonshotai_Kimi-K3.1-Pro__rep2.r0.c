static void mm3_multiply(long rows, long inner, long cols,
                         double *restrict out,
                         const double *restrict lhs,
                         const double *restrict rhs)
{
    for (long i = 0; i < rows; ++i) {
        double *out_row = out + i * cols;
        for (long j = 0; j < cols; ++j) {
            out_row[j] = 0.0;
        }
    }

    /* Cache blocking; the innermost loop accesses contiguous row elements. */
    for (long ii = 0; ii < rows; ii += 32) {
        const long i_end = (ii + 32 < rows) ? ii + 32 : rows;

        for (long jj = 0; jj < cols; jj += 128) {
            const long j_end = (jj + 128 < cols) ? jj + 128 : cols;

            for (long kk = 0; kk < inner; kk += 64) {
                const long k_end = (kk + 64 < inner) ? kk + 64 : inner;

                for (long i = ii; i < i_end; ++i) {
                    double *out_row = out + i * cols;
                    const double *lhs_row = lhs + i * inner;

                    for (long k = kk; k < k_end; ++k) {
                        const double value = lhs_row[k];
                        const double *rhs_row = rhs + k * cols;

                        for (long j = jj; j < j_end; ++j) {
                            out_row[j] += value * rhs_row[j];
                        }
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
         const double *A, const double *B, double *F, const double *C,
         const double *D, double *G)
{
    mm3_multiply(ni, nk, nj, E, A, B);
    mm3_multiply(nj, nm, nl, F, C, D);
    mm3_multiply(ni, nj, nl, G, E, F);
}
