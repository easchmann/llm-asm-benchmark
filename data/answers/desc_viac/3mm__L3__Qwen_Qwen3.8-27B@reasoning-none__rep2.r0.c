void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G) {
    /*
     * Compute:
     *   E = A * B   (ni x nj), where A is ni x nk and B is nk x nj
     *   F = C * D   (nj x nl), where C is nj x nm and D is nm x nl
     *   G = E * F   (ni x nl)
     *
     * All matrices are stored row-major.
     */
    
    long i, j, k;
    
    /* Compute E = A * B: E[i][j] = sum_k A[i][k] * B[k][j] */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }
    
    /* Compute F = C * D: F[i][j] = sum_k C[i][k] * D[k][j] */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++) {
            double sum = 0.0;
            for (k = 0; k < nm; k++) {
                sum += C[i * nm + k] * D[k * nl + j];
            }
            F[i * nl + j] = sum;
        }
    }
    
    /* Compute G = E * F: G[i][j] = sum_k E[i][k] * F[k][j] */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nl; j++) {
            double sum = 0.0;
            for (k = 0; k < nj; k++) {
                sum += E[i * nj + k] * F[k * nl + j];
            }
            G[i * nl + j] = sum;
        }
    }
}
