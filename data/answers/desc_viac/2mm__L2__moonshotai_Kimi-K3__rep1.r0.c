void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C,
         double *D)
{
    long i, j, k, l;

    /* tmp = alpha * A * B  (tmp is ni x nj, A is ni x nk, B is nk x nj) */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            tmp[i * nj + j] = 0.0;
        }
    }
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            const double *Brow = B + k * nj;
            double *Trow = tmp + i * nj;
            for (j = 0; j < nj; j++) {
                Trow[j] += a * Brow[j];
            }
        }
    }

    /* D = tmp * C + beta * D  (D is ni x nl, C is nj x nl) */
    for (i = 0; i < ni; i++) {
        for (l = 0; l < nl; l++) {
            D[i * nl + l] *= beta;
        }
    }
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double t = tmp[i * nj + j];
            const double *Crow = C + j * nl;
            double *Drow = D + i * nl;
            for (l = 0; l < nl; l++) {
                Drow[l] += t * Crow[l];
            }
        }
    }
}
