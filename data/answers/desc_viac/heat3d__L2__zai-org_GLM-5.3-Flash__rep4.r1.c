#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;
    const double c2 = 2.0;

    long nn = n * n;

    for (long t = 0; t < tsteps; t++) {
        /* B = A + 0.125*(D_i A + D_j A + D_k A) for interior points */
        for (long i = 1; i <= n - 2; i++) {
            long in = i * nn;
            long imn = (i - 1) * nn;
            long ipn = (i + 1) * nn;
            for (long j = 1; j <= n - 2; j++) {
                long ijn = in + j * n;
                long ijmn = in + (j - 1) * n;
                long ijpn = in + (j + 1) * n;
                long ijmn2 = imn + j * n;
                long ijpn2 = ipn + j * n;
                for (long k = 1; k <= n - 2; k++) {
                    double ac = A[ijn + k];
                    B[ijn + k] = ac
                        + c * (A[ijpn2 + k] - c2 * ac + A[ijmn2 + k])
                        + c * (A[ijpn + k] - c2 * ac + A[ijmn + k])
                        + c * (A[ijn + k + 1] - c2 * ac + A[ijn + k - 1]);
                }
            }
        }

        /* A = B + 0.125*(D_i B + D_j B + D_k B) for interior points */
        for (long i = 1; i <= n - 2; i++) {
            long in = i * nn;
            long imn = (i - 1) * nn;
            long ipn = (i + 1) * nn;
            for (long j = 1; j <= n - 2; j++) {
                long ijn = in + j * n;
                long ijmn = in + (j - 1) * n;
                long ijpn = in + (j + 1) * n;
                long ijmn2 = imn + j * n;
                long ijpn2 = ipn + j * n;
                for (long k = 1; k <= n - 2; k++) {
                    double bc = B[ijn + k];
                    A[ijn + k] = bc
                        + c * (B[ijpn2 + k] - c2 * bc + B[ijmn2 + k])
                        + c * (B[ijpn + k] - c2 * bc + B[ijmn + k])
                        + c * (B[ijn + k + 1] - c2 * bc + B[ijn + k - 1]);
                }
            }
        }
    }
}
