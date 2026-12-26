static void multiply(long rows, long inner, long cols,
                     double *restrict out,
                     const double *restrict left,
                     const double *restrict right)
{
    for (long i = 0; i < rows; ++i) {
        double *const out_row = out + i * cols;
        const double *const left_row = left + i * inner;

        for (long j = 0; j < cols; ++j)
            out_row[j] = 0.0;

        for (long k = 0; k < inner; ++k) {
            const double left_value = left_row[k];
            const double *const right_row = right + k * cols;

            for (long j = 0; j < cols; ++j)
                out_row[j] += left_value * right_row[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    multiply(ni, nk, nj, E, A, B);
    multiply(nj, nm, nl, F, C, D);
    multiply(ni, nj, nl, G, E, F);
}
