#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; step++) {
        // First half: compute B from A for interior points
        for (long i = 1; i <= n - 2; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        // Second half: compute A from B for interior points
        for (long i = 1; i <= n - 2; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
