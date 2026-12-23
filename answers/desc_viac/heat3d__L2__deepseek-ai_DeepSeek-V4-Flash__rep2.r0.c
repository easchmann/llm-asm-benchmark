#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long inner = n - 2;
    long stride_i = n * n;
    long stride_j = n;
    
    for (long t = 0; t < tsteps; t++) {
        // Update B from A
        for (long i = 1; i <= inner; i++) {
            long base_i = i * stride_i;
            long base_ip = (i + 1) * stride_i;
            long base_im = (i - 1) * stride_i;
            for (long j = 1; j <= inner; j++) {
                long base = base_i + j * stride_j;
                long base_jp = base + stride_j;
                long base_jm = base - stride_j;
                for (long k = 1; k <= inner; k++) {
                    long idx = base + k;
                    long ip1 = base_ip + j * stride_j + k;
                    long im1 = base_im + j * stride_j + k;
                    long jp1 = base_jp + k;
                    long jm1 = base_jm + k;
                    long kp1 = base + k + 1;
                    long km1 = base + k - 1;
                    
                    double diff = 
                        (A[ip1] - 2.0 * A[idx] + A[im1]) +
                        (A[jp1] - 2.0 * A[idx] + A[jm1]) +
                        (A[kp1] - 2.0 * A[idx] + A[km1]);
                    B[idx] = A[idx] + 0.125 * diff;
                }
            }
        }
        
        // Update A from B
        for (long i = 1; i <= inner; i++) {
            long base_i = i * stride_i;
            long base_ip = (i + 1) * stride_i;
            long base_im = (i - 1) * stride_i;
            for (long j = 1; j <= inner; j++) {
                long base = base_i + j * stride_j;
                long base_jp = base + stride_j;
                long base_jm = base - stride_j;
                for (long k = 1; k <= inner; k++) {
                    long idx = base + k;
                    long ip1 = base_ip + j * stride_j + k;
                    long im1 = base_im + j * stride_j + k;
                    long jp1 = base_jp + k;
                    long jm1 = base_jm + k;
                    long kp1 = base + k + 1;
                    long km1 = base + k - 1;
                    
                    double diff = 
                        (B[ip1] - 2.0 * B[idx] + B[im1]) +
                        (B[jp1] - 2.0 * B[idx] + B[jm1]) +
                        (B[kp1] - 2.0 * B[idx] + B[km1]);
                    A[idx] = B[idx] + 0.125 * diff;
                }
            }
        }
    }
}
