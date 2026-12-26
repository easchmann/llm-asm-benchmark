void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    long i, j, k;

    /* Apply beta scaling to C first */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            C[i * nj + j] *= beta;
        }
    }

    /* Perform the GEMM computation: C += alpha * A * B */
    for (i = 0; i < ni; i++) {
        for (k = 0; k < nk; k++) {
            double aik = alpha * A[i * nk + k];
            if (aik == 0.0) {
                continue;
            }
            for (j = 0; j < nj; j++) {
                C[i * nj + j] += aik * B[k * nj + j];
            }
        }
    }
}
