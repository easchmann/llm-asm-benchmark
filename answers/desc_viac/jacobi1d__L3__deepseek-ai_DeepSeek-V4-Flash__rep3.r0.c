#include <math.h>

void jacobi1d(long tsteps, long n, double *A, double *B) {
    long i, t;
    double *a = A;
    double *b = B;

    for (t = 0; t < tsteps; t++) {
        // Update B interior using A
        for (i = 1; i < n - 1; i++) {
            b[i] = (a[i-1] + a[i] + a[i+1]) / 3.0;
        }
        // Update A interior using B (already updated)
        for (i = 1; i < n - 1; i++) {
            a[i] = (b[i-1] + b[i] + b[i+1]) / 3.0;
        }
    }
}
