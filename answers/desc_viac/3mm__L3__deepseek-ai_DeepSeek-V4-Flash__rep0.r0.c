```c
#include <math.h>

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G) {
    // Compute E = A * B (ni x nj) from A (ni x nk) and B (nk x nj)
    for (long i = 0; i < ni; ++i) {
        for (long j = 0; j < nj; ++j) {
            double sum = 0.0;
            for (long k = 0; k < nk; ++k) {
                sum += A[i * nk + k] * B[k * nj + j];
            }
            E[i * nj + j] = sum;
        }
    }
    
    // Compute F = C * D (nj x nl) from C (nj x nm) and D (nm x nl)
    for (long j = 0; j < nj; ++j) {
        for (long l = 0; l < nl; ++l) {
            double sum = 0.0;
            for (long m = 0; m < nm; ++m) {
                sum += C[j * nm + m] * D[m * nl + l];
            }
            F[j * nl + l] = sum;
        }
    }
    
    // Compute G = E * F (ni x nl) from E (ni x nj) and F (nj x nl)
    for (long i = 0; i < ni; ++i) {
        for (long l = 0; l < nl; ++l) {
            double sum = 0.0;
            for (long j = 0; j < nj; ++j) {
                sum += E[i * nj + j] * F[j * nl + l];
            }
            G[i * nl + l] = sum;
        }
    }
}
