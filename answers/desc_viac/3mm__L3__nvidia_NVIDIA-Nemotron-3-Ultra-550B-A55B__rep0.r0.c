void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G) {
    // E = A * B (ni x nk * nk x nj)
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

    // F = C * D (nj x nm * nm x nl)
    for (long j = 0; j < nj; ++j) {
        for (long l = 0; l < nl; ++l) {
            F[j * nl + l] = 0.0;
        }
    }
    for (long j = 0; j < nj; ++j) {
        for (long m = 0; m < nm; ++m) {
            double cjm = C[j * nm + m];
            for (long l = 0; l < nl; ++l) {
                F[j * nl + l] += cjm * D[m * nl + l];
            }
        }
    }

    // G = E * F (ni x nj * nj x nl)
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            G[i * nl + l] = 0.0;
        }
    }
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double eij = E[i * nj + j];
            for (long l = 0; l < nl; ++l) {
                G[i * nl + l] += eij * F[j * nl + l];
            }
        }
    }
}
