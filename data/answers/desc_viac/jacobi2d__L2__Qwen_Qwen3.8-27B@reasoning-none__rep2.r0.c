#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;
    long idx, idx_l, idx_r, idx_u, idx_d;
    double val;

    for (t = 0; t < tsteps; t++) {
        /* First half: compute B from A for interior points */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                idx = i * n + j;
                idx_l = idx - 1;
                idx_r = idx + 1;
                idx_u = idx - n;
                idx_d = idx + n;
                B[idx] = 0.2 * (A[idx] + A[idx_l] + A[idx_r] + A[idx_u] + A[idx_d]);
            }
        }

        /* Second half: compute A from B for interior points */
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                idx = i * n + j;
                idx_l = idx - 1;
                idx_r = idx + 1;
                idx_u = idx - n;
                idx_d = idx + n;
                A[idx] = 0.2 * (B[idx] + B[idx_l] + B[idx_r] + B[idx_u] + B[idx_d]);
            }
        }
    }
}
