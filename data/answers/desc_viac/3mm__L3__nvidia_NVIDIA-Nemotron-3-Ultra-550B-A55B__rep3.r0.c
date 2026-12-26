void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    /* Compute E = A * B (ni x nj) */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            E[i * nj + j] = 0.0;
        }
    }
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nk; ++k) {
            double aik = A[i * nk + k];
            for (long j = 0; j < nj; ++j) {
                E[i * nj + j] += aik * B[k * nj + j];
            }
        }
    }

    /* Compute F = C * D (nj x nl) */
    for (long i = 0; i < nj; ++i) {
        for (long j = 0; j < nl; ++j) {
            F[i * nl + j] = 0.0;
        }
    }
    for (long i = 0; i < nj; ++i) {
        for (long k = 0; k < nm; ++k) {
            double cik = C[i * nm + k];
            for (long j = 0; j < nl; ++j) {
                F[i * nl + j] += cik * D[k * nl + j];
            }
        }
    }

    /* Compute G = E * F (ni x nl) */
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nl; ++j) {
            G[i * nl + j] = 0.0;
        }
    }
    for (long i = 0; i < ni; ++i) {
        for (long k = 0; k < nj; ++k) {
            double eik = E[i * nj + k];
            for (long j = 0; j < nl; ++j) {
                G[i * nl + j] += eik * F[k * nl + j];
            }
        }
    }
}
