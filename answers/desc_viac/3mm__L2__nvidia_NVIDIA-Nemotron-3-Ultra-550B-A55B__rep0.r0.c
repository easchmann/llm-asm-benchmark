void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G) {
    long i, j, k;

    // Initialize E (ni x nj) to zero
    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nj; ++j) {
            E[i * nj + j] = 0.0;
        }
    }

    // Compute E = A * B  (ni x nk) * (nk x nj)
    for (i = 0; i < ni; ++i) {
        for (k = 0; k < nk; ++k) {
            double a_ik = A[i * nk + k];
            for (j = 0; j < nj; ++j) {
                E[i * nj + j] += a_ik * B[k * nj + j];
            }
        }
    }

    // Initialize F (nj x nl) to zero
    for (i = 0; i < nj; ++i) {
        for (j = 0; j < nl; ++j) {
            F[i * nl + j] = 0.0;
        }
    }

    // Compute F = C * D  (nj x nm) * (nm x nl)
    for (i = 0; i < nj; ++i) {
        for (k = 0; k < nm; ++k) {
            double c_ik = C[i * nm + k];
            for (j = 0; j < nl; ++j) {
                F[i * nl + j] += c_ik * D[k * nl + j];
            }
        }
    }

    // Initialize G (ni x nl) to zero
    for (i = 0; i < ni; ++i) {
        for (j = 0; j < nl; ++j) {
            G[i * nl + j] = 0.0;
        }
    }

    // Compute G = E * F  (ni x nj) * (nj x nl)
    for (i = 0; i < ni; ++i) {
        for (k = 0; k < nj; ++k) {
            double e_ik = E[i * nj + k];
            for (j = 0; j < nl; ++j) {
                G[i * nl + j] += e_ik * F[k * nl + j];
            }
        }
    }
}
