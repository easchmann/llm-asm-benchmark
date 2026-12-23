#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;
    long n2 = n * n;

    for (long t = 0; t < tsteps; t++) {
        /* B = A + c * laplacian(A) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = i * n2 + j * n;
                for (long k = 1; k <= n - 2; k++) {
                    double a = A[base + k];
                    double di = A[base + n2 + k] - 2.0 * a + A[base - n2 + k];
                    double dj = A[base + n + k] - 2.0 * a + A[base - n + k];
                    double dk = A[base + k + 1] - 2.0 * a + A[base + k - 1];
                    B[base + k] = a + c * (di + dj + dk);
                }
            }
        }

        /* A = B + c * laplacian(B) on interior points */
        for (long i = 1; i <= n - 2; i++) {
            for (long j = 1; j <= n - 2; j++) {
                long base = i * n2 + j * n;
                for (long k = 1; k <= n - 2; k++) {
                    double b = B[base + k];
                    double di = B[base + n2 + k] - 2.0 * b + B[base - n2 + k];
                    double dj = B[base + n + k] - 2.0 * b + B[base - n + k];
                    double dk = B[base + k + 1] - 2.0 * b + B[base + k - 1];
                    A[base + k] = b + c * (di + dj + dk);
                }
            }
        }
    }
}
