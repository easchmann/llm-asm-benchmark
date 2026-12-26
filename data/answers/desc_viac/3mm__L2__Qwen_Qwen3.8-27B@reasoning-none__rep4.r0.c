#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    /*
     * Compute G = (A B)(C D)
     * A: ni x nk
     * B: nk x nj
     * C: nj x nm
     * D: nm x nl
     * E: ni x nj (scratch, intermediate A*B)
     * F: nj x nl (scratch, intermediate C*D)
     * G: ni x nl (output)
     *
     * Step 1: E = A * B  (ni x nj)
     * Step 2: F = C * D  (nj x nl)
     * Step 3: G = E * F  (ni x nl)
     */
    
    long i, j, k;
    
    /* Compute E = A * B */
    for (i = 0; i < ni; i++) {
        for (j = 0; j < nj; j++) {
            double sum = 0.0;
            for (k = 0; k < nk; k++) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }
    
    /* Compute F = C * D */
    for (i = 0; i < nj; i++) {
        for (j = 0; j < nl; j++) {
            double sum = 0.0;
            for (k = 0; k < nm; k++) {
                sum += C[i * nm + k] * D[k * nl + j];
            }
            F[i * nl + j] = sum;
        }
    }
    
    /* Compute G = E * F */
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
