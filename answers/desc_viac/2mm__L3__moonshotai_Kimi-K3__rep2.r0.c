void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp = alpha * (A * B) */
    for (long i = 0; i < ni; i++) {
        double *trow = tmp + i * nj;
        for (long j = 0; j < nj; j++)
            trow[j] = 0.0;
        for (long k = 0; k < nk; k++) {
            double aik = alpha * A[i * nk + k];
            const double *Brow = B + k * nj;
            for (long j = 0; j < nj; j++)
                trow[j] += aik * Brow[j];
        }
    }

    /* D = beta * D + tmp * C */
    for (long i = 0; i < ni; i++) {
        double *Drow = D + i * nl;
        const double *trow = tmp + i * nj;
        for (long l = 0; l < nl; l++)
            Drow[l] *= beta;
        for (long j = 0; j < nj; j++) {
            double tij = trow[j];
            const double *Crow = C + j * nl;
            for (long l = 0; l < nl; l++)
                Drow[l] += tij * Crow[l];
        }
    }
}
