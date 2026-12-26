#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long t, i, j, k;
    long n2 = n * n;

    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (j = 1; j < n - 1; j++) {
                long i_n2_j_n = i_n2 + j * n;
                long ip1_n2_j_n = ip1_n2 + j * n;
                long im1_n2_j_n = im1_n2 + j * n;
                long i_n2_jp1_n = i_n2 + (j + 1) * n;
                long i_n2_jm1_n = i_n2 + (j - 1) * n;
                for (k = 1; k < n - 1; k++) {
                    long idx = i_n2_j_n + k;
                    double a_ijk = A[idx];
                    double a_ip1 = A[ip1_n2_j_n + k];
                    double a_im1 = A[im1_n2_j_n + k];
                    double a_jp1 = A[i_n2_jp1_n + k];
                    double a_jm1 = A[i_n2_jm1_n + k];
                    double a_kp1 = A[idx + 1];
                    double a_km1 = A[idx - 1];
                    B[idx] = 0.125 * (a_ip1 - 2.0 * a_ijk + a_im1)
                           + 0.125 * (a_jp1 - 2.0 * a_ijk + a_jm1)
                           + 0.125 * (a_kp1 - 2.0 * a_ijk + a_km1)
                           + a_ijk;
                }
            }
        }

        /* Update A from B */
        for (i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (j = 1; j < n - 1; j++) {
                long i_n2_j_n = i_n2 + j * n;
                long ip1_n2_j_n = ip1_n2 + j * n;
                long im1_n2_j_n = im1_n2 + j * n;
                long i_n2_jp1_n = i_n2 + (j + 1) * n;
                long i_n2_jm1_n = i_n2 + (j - 1) * n;
                for (k = 1; k < n - 1; k++) {
                    long idx = i_n2_j_n + k;
                    double b_ijk = B[idx];
                    double b_ip1 = B[ip1_n2_j_n + k];
                    double b_im1 = B[im1_n2_j_n + k];
                    double b_jp1 = B[i_n2_jp1_n + k];
                    double b_jm1 = B[i_n2_jm1_n + k];
                    double b_kp1 = B[idx + 1];
                    double b_km1 = B[idx - 1];
                    A[idx] = 0.125 * (b_ip1 - 2.0 * b_ijk + b_im1)
                           + 0.125 * (b_jp1 - 2.0 * b_ijk + b_jm1)
                           + 0.125 * (b_kp1 - 2.0 * b_ijk + b_km1)
                           + b_ijk;
                }
            }
        }
    }
}
