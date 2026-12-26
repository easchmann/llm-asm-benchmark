#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long n2 = n * n;
    long idx;

    for (t = 0; t < tsteps; t++) {
        /* First half-step: compute B from A for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    idx = (i * n + j) * n + k;
                    /* D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
                    /* D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] */
                    /* D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] */
                    double Ai = A[idx];
                    double Di = A[idx + n2] - 2.0 * Ai + A[idx - n2];
                    double Dj = A[idx + n] - 2.0 * Ai + A[idx - n];
                    double Dk = A[idx + 1] - 2.0 * Ai + A[idx - 1];
                    B[idx] = Ai + 0.125 * (Di + Dj + Dk);
                }
            }
        }

        /* Second half-step: compute A from B for interior points */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    idx = (i * n + j) * n + k;
                    double Bi = B[idx];
                    double Di = B[idx + n2] - 2.0 * Bi + B[idx - n2];
                    double Dj = B[idx + n] - 2.0 * Bi + B[idx - n];
                    double Dk = B[idx + 1] - 2.0 * Bi + B[idx - 1];
                    A[idx] = Bi + 0.125 * (Di + Dj + Dk);
                }
            }
        }
    }
}
