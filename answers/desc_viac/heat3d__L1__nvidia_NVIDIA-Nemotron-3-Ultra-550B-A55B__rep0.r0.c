#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    const double factor = 0.125;
    const long n2 = n * n;
    const long n3 = n2 * n;

    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (long j = 1; j < n - 1; j++) {
                long ij_n = i_n2 + j * n;
                long ip1j_n = ip1_n2 + j * n;
                long im1j_n = im1_n2 + j * n;
                long ijp1_n = i_n2 + (j + 1) * n;
                long ijm1_n = i_n2 + (j - 1) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = ij_n + k;
                    double a = A[idx];
                    B[idx] = a
                           + factor * (A[ip1j_n + k] - 2.0 * a + A[im1j_n + k])
                           + factor * (A[ijp1_n + k] - 2.0 * a + A[ijm1_n + k])
                           + factor * (A[idx + 1] - 2.0 * a + A[idx - 1]);
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (long j = 1; j < n - 1; j++) {
                long ij_n = i_n2 + j * n;
                long ip1j_n = ip1_n2 + j * n;
                long im1j_n = im1_n2 + j * n;
                long ijp1_n = i_n2 + (j + 1) * n;
                long ijm1_n = i_n2 + (j - 1) * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = ij_n + k;
                    double b = B[idx];
                    A[idx] = b
                           + factor * (B[ip1j_n + k] - 2.0 * b + B[im1j_n + k])
                           + factor * (B[ijp1_n + k] - 2.0 * b + B[ijm1_n + k])
                           + factor * (B[idx + 1] - 2.0 * b + B[idx - 1]);
                }
            }
        }
    }
}
