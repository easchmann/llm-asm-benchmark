```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // First update A: A = A + u1*v1^T + u2*v2^T
    for (long i = 0; i < n; ++i) {
        const double u1_i = u1[i];
        const double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Update x: x = x + beta * A^T * y + z
    // Compute A^T * y into a temporary array (since A is being updated, but we need the updated A)
    // We can compute in-place if we are careful: x[i] += beta * sum_j A[j*n + i] * y[j] + z[i]
    // But since x is also used later for w, we update it fully first.
    // Use a temporary array for the result of A^T * y to avoid overwriting x prematurely if alpha uses updated x.
    // Since x is both input and output, we can compute the update directly because we read old x only at the assignment.
    // Actually, for x we only add, so no need to read old x after modification of x for the same element.
    // We'll compute sum in a temp and then update x.
    
    // Allocate a temporary array for A^T * y (we'll use a VLA since n is runtime)
    // But C11 allows VLAs; however, we can also compute directly in two passes.
    // Simpler: compute temp vector t[n] = A^T * y (using updated A)
    double temp[n];
    for (long j = 0; j < n; ++j) {
        double sum = 0.0;
        for (long i = 0; i < n; ++i) {
            sum += A[i*n + j] * y[i]; // A^T[j,i] = A[i,j]
        }
        temp[j] = sum;
    }
    for (long i = 0; i < n; ++i) {
        x[i] += beta * temp[i] + z[i];
    }

    // Update w: w = w + alpha * A * x_new (where x_new is updated x)
    // compute w[i] += alpha * sum_j A[i*n + j] * x[j]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
