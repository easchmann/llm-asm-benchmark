#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, t;
    const double c = 0.125;

    for (t = 0; t < tsteps; t++) {
        /* B <- stencil of A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double aijk = A[idx];
                    B[idx] = aijk
                        + c * (A[idx + n * n]        - 2.0 * aijk + A[idx - n * n])
                        + c * (A[idx + n]            - 2.0 * aijk + A[idx - n])
                        + c * (A[idx + 1]            - 2.0 * aijk + A[idx - 1]);
                }
            }
        }

        /* A <- stencil of B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                for (k = 1; k <= n - 2; k++) {
                    long idx = (i * n + j) * n + k;
                    double bijk = B[idx];
                    A[idx] = bijk
                        + c * (B[idx + n * n]        - 2.0 * bijk + B[idx - n * n])
                        + c * (B[idx + n]            - 2.0 * bijk + B[idx - n])
                        + c * (B[idx + 1]            - 2.0 * bijk + B[idx - 1]);
                }
            }
        }
    }
}
