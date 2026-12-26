#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    long i, j, k, t;
    double c0 = 0.125;
    double c1 = 1.0 / 6.0;

    for (t = 0; t < tsteps; ++t) {
        /* A -> B */
        for (i = 1; i < n - 1; ++i) {
            for (j = 1; j < n - 1; ++j) {
                for (k = 1; k < n - 1; ++k) {
                    double center = A[(i * n + j) * n + k];
                    B[(i * n + j) * n + k] = c0 * (
                        A[(i * n + j) * n + (k - 1)] +
                        A[(i * n + j) * n + (k + 1)] +
                        A[(i * n + (j - 1)) * n + k] +
                        A[(i * n + (j + 1)) * n + k] +
                        A[((i - 1) * n + j) * n + k] +
                        A[((i + 1) * n + j) * n + k] -
                        6.0 * center) + (1.0 - 6.0 * c0) * center;
                }
            }
        }
        /* B -> A */
        for (i = 1; i < n - 1; ++i) {
            for (j = 1; j < n - 1; ++j) {
                for (k = 1; k < n - 1; ++k) {
                    double center = B[(i * n + j) * n + k];
                    A[(i * n + j) * n + k] = c0 * (
                        B[(i * n + j) * n + (k - 1)] +
                        B[(i * n + j) * n + (k + 1)] +
                        B[(i * n + (j - 1)) * n + k] +
                        B[(i * n + (j + 1)) * n + k] +
                        B[((i - 1) * n + j) * n + k] +
                        B[((i + 1) * n + j) * n + k] -
                        6.0 * center) + (1.0 - 6.0 * c0) * center;
                }
            }
        }
    }

    (void)c1;
}
