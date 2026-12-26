#include <stddef.h>

void jacobi2d(long tsteps, long n, double *A, double *B) {
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_n_plus = (i + 1) * n;
            long i_n_minus = (i - 1) * n;
            for (long j = 1; j < n - 1; j++) {
                B[i_n + j] = 0.2 * (A[i_n + j] + A[i_n + j - 1] + A[i_n + j + 1]
                                    + A[i_n_plus + j] + A[i_n_minus + j]);
            }
        }
        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long i_n_plus = (i + 1) * n;
            long i_n_minus = (i - 1) * n;
            for (long j = 1; j < n - 1; j++) {
                A[i_n + j] = 0.2 * (B[i_n + j] + B[i_n + j - 1] + B[i_n + j + 1]
                                    + B[i_n_plus + j] + B[i_n_minus + j]);
            }
        }
    }
}
