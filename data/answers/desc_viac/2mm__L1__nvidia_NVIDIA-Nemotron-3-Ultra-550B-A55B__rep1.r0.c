void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp = alpha * A * B */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] = 0.0;
        }
    }

    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double a = A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                tmp[i * nj + j] += a * B[k * nj + j];
            }
        }
    }

    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            tmp[i * nj + j] *= alpha;
        }
    }

    /* D = beta * D + tmp * C */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nl; ++j) {
            D[i * nl + j] *= beta;
        }
    }

    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nj; ++k) {
            double t = tmp[i * nj + k];
            for (long j = 0; j < nl; ++j) {
                D[i * nl + j] += t * C[k * nl + j];
            }
        }
    }
}
