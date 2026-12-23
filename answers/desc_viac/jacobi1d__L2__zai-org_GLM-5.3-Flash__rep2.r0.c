#include <stddef.h>

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        /* First half-step: B_i = (A_{i-1} + A_i + A_{i+1}) / 3 */
        for (long i = 1; i <= n - 2; ++i) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }

        /* Second half-step: A_i = (B_{i-1} + B_i + B_{i+1}) / 3 */
        for (long i = 1; i <= n - 2; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
