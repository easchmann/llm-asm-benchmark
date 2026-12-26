#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    
    for (long step = 0; step < tsteps; step++) {
        /* First half-step: compute B from A */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double A_i = A[idx];
                    double A_ip1 = A[idx + n2];
                    double A_im1 = A[idx - n2];
                    double A_jp1 = A[idx + n];
                    double A_jm1 = A[idx - n];
                    double A_kp1 = A[idx + 1];
                    double A_km1 = A[idx - 1];
                    
                    double Di = A_ip1 - 2.0 * A_i + A_im1;
                    double Dj = A_jp1 - 2.0 * A_i + A_jm1;
                    double Dk = A_kp1 - 2.0 * A_i + A_km1;
                    
                    B[idx] = A_i + 0.125 * (Di + Dj + Dk);
                }
            }
        }
        
        /* Second half-step: compute A from B */
        for (long i = 1; i < n - 1; i++) {
            for (long j = 1; j < n - 1; j++) {
                for (long k = 1; k < n - 1; k++) {
                    long idx = (i * n + j) * n + k;
                    double B_i = B[idx];
                    double B_ip1 = B[idx + n2];
                    double B_im1 = B[idx - n2];
                    double B_jp1 = B[idx + n];
                    double B_jm1 = B[idx - n];
                    double B_kp1 = B[idx + 1];
                    double B_km1 = B[idx - 1];
                    
                    double Di = B_ip1 - 2.0 * B_i + B_im1;
                    double Dj = B_jp1 - 2.0 * B_i + B_jm1;
                    double Dk = B_kp1 - 2.0 * B_i + B_km1;
                    
                    A[idx] = B_i + 0.125 * (Di + Dj + Dk);
                }
            }
        }
    }
}
