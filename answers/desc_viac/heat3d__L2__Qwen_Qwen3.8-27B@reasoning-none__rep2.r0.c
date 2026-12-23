#include <stdlib.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    /*
     * Memory layout: element (i, j, k) is at index (i*n + j)*n + k.
     * We perform tsteps steps. Each "step" consists of:
     *   1. Compute B from A (interior points only)
     *   2. Compute A from B (interior points only)
     *
     * The update for interior point (i,j,k):
     *   new = A[i,j,k] + 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
     *                              + A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
     *                              + A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
     */

    long i, j, k, t;

    for (t = 0; t < tsteps; t++) {
        /* First half: compute B interior from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double a_ijk = A[idx];
                    double a_ip1_jk = A[idx + n * n];       /* A[i+1,j,k] */
                    double a_im1_jk = A[idx - n * n];       /* A[i-1,j,k] */
                    double a_ijp1_k = A[idx + n];           /* A[i,j+1,k] */
                    double a_ijm1_k = A[idx - n];           /* A[i,j-1,k] */
                    double a_ijkp1 = A[idx + 1];            /* A[i,j,k+1] */
                    double a_ijklm1 = A[idx - 1];           /* A[i,j,k-1] */

                    double di = a_ip1_jk - 2.0 * a_ijk + a_im1_jk;
                    double dj = a_ijp1_k - 2.0 * a_ijk + a_ijm1_k;
                    double dk = a_ijkp1 - 2.0 * a_ijk + a_ijklm1;

                    B[idx] = a_ijk + 0.125 * (di + dj + dk);
                }
            }
        }

        /* Second half: compute A interior from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double b_ijk = B[idx];
                    double b_ip1_jk = B[idx + n * n];       /* B[i+1,j,k] */
                    double b_im1_jk = B[idx - n * n];       /* B[i-1,j,k] */
                    double b_ijp1_k = B[idx + n];           /* B[i,j+1,k] */
                    double b_ijm1_k = B[idx - n];           /* B[i,j-1,k] */
                    double b_ijkp1 = B[idx + 1];            /* B[i,j,k+1] */
                    double b_ijklm1 = B[idx - 1];           /* B[i,j,k-1] */

                    double di = b_ip1_jk - 2.0 * b_ijk + b_im1_jk;
                    double dj = b_ijp1_k - 2.0 * b_ijk + b_ijm1_k;
                    double dk = b_ijkp1 - 2.0 * b_ijk + b_ijklm1;

                    A[idx] = b_ijk + 0.125 * (di + dj + dk);
                }
            }
        }
    }
}
