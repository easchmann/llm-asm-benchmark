static void mm3_multiply(long rows, long inner, long cols,
                         double *restrict out,
                         const double *restrict left,
                         const double *restrict right)
{
    for (long i = 0; i < rows; ++i) {
        double *restrict out_row = out + i * cols;
        const double *restrict left_row = left + i * inner;

        /* All inner dimensions are at least one, so k = 0 can initialize
           the output row without reading its previous contents. */
        const double first = left_row[0];
        for (long j = 0; j < cols; ++j) {
            out_row[j] = first * right[j];
        }

        for (long k = 1; k < inner; ++k) {
            const double value = left_row[k];
            const double *restrict right_row = right + k * cols;

            for (long j = 0; j < cols; ++j) {
                out_row[j] += value * right_row[j];
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    mm3_multiply(ni, nk, nj, E, A, B);
    mm3_multiply(nj, nm, nl, F, C, D);
    mm3_multiply(ni, nj, nl, G, E, F);
}
