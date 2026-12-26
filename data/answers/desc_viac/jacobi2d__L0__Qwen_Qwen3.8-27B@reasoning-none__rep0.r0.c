#include <math.h>

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* First half-step: update B from A */
        for (long i = 1; i < n - 1; i++) {
            long row_offset = i * n;
            long prev_row_offset = (i - 1) * n;
            long next_row_offset = (i + 1) * n;
            for (long j = 1; j < n - 1; j++) {
                B[row_offset + j] = 0.2 * (A[row_offset + j] + A[row_offset + j - 1] + A[row_offset + j + 1]
                                          + A[next_row_offset + j] + A[prev_row_offset + j]);
            }
        }
        /* Second half-step: update A from B */
        for (long i = 1; i < n - 1; i++) {
            long row_offset = i * n;
            long prev_row_offset = (i - 1) * n;
            long next_row_offset = (i + 1) * n;
            for (long j = 1; j < n - 1; j++) {
                A[row_offset + j] = 0.2 * (B[row_offset + j] + B[row_offset + j - 1] + B[row_offset + j + 1]
                                          + B[next_row_offset + j] + B[prev_row_offset + j]);
            }
        }
    }
}
