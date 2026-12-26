static void matmul(long rows, long inner, long cols,
                   double *restrict out,
                   const double *restrict left,
                   const double *restrict right)
{
    for (long i = 0; i < rows; ++i) {
        double *restrict out_row = out + i * cols;
        const double *restrict left_row = left + i * inner;

        for (long j = 0; j < cols; ++j) {
            out_row[j] = 0.0;
        }

        for (long k = 0; k < inner; ++k) {
            const double left_ik = left_row[k];
            const double *restrict right_row = right + k * cols;

            for (long j = 0; j < cols; ++j) {
                out_row[j] += left_ik * right_row[j];
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    matmul(ni, nk, nj, E, A, B);
    matmul(nj, nm, nl, F, C, D);
    matmul(ni, nj, nl, G, E, F);
}
