static void multiply(long rows, long inner, long cols,
                     double *restrict c,
                     const double *restrict a,
                     const double *restrict b)
{
    for (long i = 0; i < rows; ++i) {
        const double *arow = a + i * inner;
        double *crow = c + i * cols;

        for (long j = 0; j < cols; ++j) {
            crow[j] = 0.0;
        }

        for (long k = 0; k < inner; ++k) {
            const double aik = arow[k];
            const double *brow = b + k * cols;

            for (long j = 0; j < cols; ++j) {
                crow[j] += aik * brow[j];
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    multiply(ni, nk, nj, E, A, B);
    multiply(nj, nm, nl, F, C, D);
    multiply(ni, nj, nl, G, E, F);
}
