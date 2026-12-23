void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C, double *D)
{
    /* The arrays are documented as non-overlapping; local restrict
       pointers let the compiler exploit that for vectorization. */
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict c = C;
    double *restrict t = tmp;
    double *restrict d = D;

    long i, j, k, l;

    /* tmp = A * B  (ni x nj), using an i-k-j loop order so the
       innermost loop walks contiguous rows of B and tmp. */
    for (i = 0; i < ni; i++) {
        double *restrict ti = t + i * nj;
        const double *restrict ai = a + i * nk;

        for (j = 0; j < nj; j++)
            ti[j] = 0.0;

        for (k = 0; k < nk; k++) {
            const double aik = ai[k];
            const double *restrict bk = b + k * nj;
            for (j = 0; j < nj; j++)
                ti[j] += aik * bk[j];
        }
    }

    /* D = alpha * tmp * C + beta * D, again with a unit-stride
       innermost loop over the rows of C and D. */
    for (i = 0; i < ni; i++) {
        double *restrict di = d + i * nl;
        const double *restrict ti = t + i * nj;

        for (l = 0; l < nl; l++)
            di[l] *= beta;

        for (j = 0; j < nj; j++) {
            const double tij = alpha * ti[j];
            const double *restrict cj = c + j * nl;
            for (l = 0; l < nl; l++)
                di[l] += tij * cj[l];
        }
    }
}
