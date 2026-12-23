void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    /*
     * Compute:
     *   E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
     *   F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
     *   G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
     *
     * All matrices are row-major.
     */
    
    /* Step 1: Compute E = A * B */
    /* A is ni x nk, B is nk x nj, E is ni x nj */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }
    
    /* Step 2: Compute F = C * D */
    /* C is nj x nm, D is nm x nl, F is nj x nl */
    for (long i = 0; i < nj; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = 0.0;
            for (long k = 0; k < nm; k++) {
                sum += C[i * nm + k] * D[k * nl + j];
            }
            F[i * nl + j] = sum;
        }
    }
    
    /* Step 3: Compute G = E * F */
    /* E is ni x nj, F is nj x nl, G is ni x nl */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nl; j++) {
            double sum = 0.0;
            for (long k = 0; k < nj; k++) {
                sum += E[i * nj + k] * F[k * nl + j];
            }
            G[i * nl + j] = sum;
        }
    }
}
