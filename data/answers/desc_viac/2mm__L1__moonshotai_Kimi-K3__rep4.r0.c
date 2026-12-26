void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    /* The caller guarantees no two arrays overlap, so restrict is valid
       and enables the compiler to vectorize the inner loops. */
    const double *restrict Ar = A;
    const double *restrict Br = B;
    const double *restrict Cr = C;
    double *restrict Tr = tmp;
    double *restrict Dr = D;
    long i, j, k;

    /* tmp(i,j) = alpha * sum_k A(i,k) * B(k,j) */
    for (i = 0; i < ni; i++) {
        double *restrict trow = Tr + i * nj;
        for (j = 0; j < nj; j++)
            trow[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double a = alpha * Ar[i * nk + k];
            const double *restrict brow = Br + k * nj;
            for (j = 0; j < nj; j++)
                trow[j] += a * brow[j];
        }
    }

    /* D(i,j) = beta * D(i,j) + sum_k tmp(i,k) * C(k,j) */
    for (i = 0; i < ni; i++) {
        double *restrict drow = Dr + i * nl;
        for (j = 0; j < nl; j++)
            drow[j] *= beta;
        for (k = 0; k < nj; k++) {
            const double t = Tr[i * nj + k];
            const double *restrict crow = Cr + k * nl;
            for (j = 0; j < nl; j++)
                drow[j] += t * crow[j];
        }
    }
}
