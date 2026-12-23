void mm3(long ni, long nj, long nk, long nl, long nm,
        double *E, const double *A, const double *B,
        double *F, const double *C, const double *D,
        double *G)
{
    // Step 1: E = A * B   (ni x nj)
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }

    // Step 2: F = C * D   (nj x nl)
    for (long i = 0; i < nj; ++i) {
        for (long j = 0; j < nl; ++j) {
            double sum = 0.0;
            for (long m = 0; m < nm; ++m) {
                sum += C[i * nm + m] * D[m * nl + j];
            }
            F[i * nl + j] = sum;
        }
    }

    // Step 3: G = E * F   (ni x nl)
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nl; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nj; ++k) {
                sum += E[i * nj + k] * F[k * nl + j];
            }
            G[i * nl + j] = sum;
        }
    }
}
