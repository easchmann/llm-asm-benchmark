#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    long n2_minus_n = n2 - n;  // (n-1)*n
    long n_minus_1 = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        // Update B from A
        for (long i = 1; i < n - 1; ++i) {
            long i_n2 = i * n2;
            for (long j = 1; j < n - 1; ++j) {
                long idx = i_n2 + j * n;
                for (long k = 1; k < n - 1; ++k) {
                    long ip = idx + n;  // i+1
                    long im = idx - n;  // i-1
                    long jp = idx + 1;  // j+1 (note: within row)
                    long jm = idx - 1;  // j-1
                    long kp = idx + 1;  // k+1
                    long km = idx - 1;  // k-1

                    // Actually we need separate indices for j and k
                    // Let's compute properly:
                    long base = i_n2 + j * n + k;
                    long ip_idx = (i+1)*n2 + j*n + k;
                    long im_idx = (i-1)*n2 + j*n + k;
                    long jp_idx = i_n2 + (j+1)*n + k;
                    long jm_idx = i_n2 + (j-1)*n + k;
                    long kp_idx = i_n2 + j*n + (k+1);
                    long km_idx = i_n2 + j*n + (k-1);

                    double center = A[base];
                    double sum = center
                        + 0.125 * (A[ip_idx] - 2.0*center + A[im_idx])
                        + 0.125 * (A[jp_idx] - 2.0*center + A[jm_idx])
                        + 0.125 * (A[kp_idx] - 2.0*center + A[km_idx]);
                    B[base] = sum;
                }
            }
        }

        // Update A from B
        for (long i = 1; i < n - 1; ++i) {
            long i_n2 = i * n2;
            for (long j = 1; j < n - 1; ++j) {
                long j_n = j * n;
                for (long k = 1; k < n - 1; ++k) {
                    long base = i_n2 + j_n + k;
                    long ip_idx = (i+1)*n2 + j_n + k;
                    long im_idx = (i-1)*n2 + j_n + k;
                    long jp_idx = i_n2 + (j+1)*n + k;
                    long jm_idx = i_n2 + (j-1)*n + k;
                    long kp_idx = i_n2 + j_n + (k+1);
                    long km_idx = i_n2 + j_n + (k-1);

                    double center = B[base];
                    double sum = center
                        + 0.125 * (B[ip_idx] - 2.0*center + B[im_idx])
                        + 0.125 * (B[jp_idx] - 2.0*center + B[jm_idx])
                        + 0.125 * (B[kp_idx] - 2.0*center + B[km_idx]);
                    A[base] = sum;
                }
            }
        }
    }
}
