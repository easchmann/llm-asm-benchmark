#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c0 = 0.0;
    const double c1 = 0.125;
    const double c2 = -0.25;  /* 0.125 * (-2) */

    long n2 = n - 2;

    for (long t = 0; t < tsteps; t++) {
        /* B = A + 0.125*(D_i A + D_j A + D_k A) for interior points */
        for (long i = 1; i <= n2; i++) {
            long in = (i * n) * n;
            long imn = ((i - 1) * n) * n;
            long ipn = ((i + 1) * n) * n;
            for (long j = 1; j <= n2; j++) {
                long ijn = in + j * n;
                long ijmn = imn + j * n;
                long ijpn = ipn + j * n;
                long ijm1n = in + (j - 1) * n;
                long ijp1n = in + (j + 1) * n;
                for (long k = 1; k <= n2; k++) {
                    double a = A[ijn + k];
                    double sum = c0 * a;
                    sum += c1 * (A[ijn + k + 1] + A[ijn + k - 1]);
                    sum += c1 * (A[ijp1n + k] + A[ijm1n + k]);
                    sum += c1 * (A[ijpn + k] + A[ijmn + k]);
                    sum += c2 * a;
                    B[ijn + k] = sum;
                }
            }
        }

        /* A = B + 0.125*(D_i B + D_j B + D_k B) for interior points */
        for (long i = 1; i <= n2; i++) {
            long in = (i * n) * n;
            long imn = ((i - 1) * n) * n;
            long ipn = ((i + 1) * n) * n;
            for (long j = 1; j <= n2; j++) {
                long ijn = in + j * n;
                long ijmn = imn + j * n;
                long ijpn = ipn + j * n;
                long ijm1n = in + (j - 1) * n;
                long ijp1n = in + (j + 1) * n;
                for (long k = 1; k <= n2; k++) {
                    double b = B[ijn + k];
                    double sum = c0 * b;
                    sum += c1 * (B[ijn + k + 1] + B[ijn + k - 1]);
                    sum += c1 * (B[ijp1n + k] + B[ijm1n + k]);
                    sum += c1 * (B[ijpn + k] + B[ijmn + k]);
                    sum += c2 * b;
                    A[ijn + k] = sum;
                }
            }
        }
    }
}
