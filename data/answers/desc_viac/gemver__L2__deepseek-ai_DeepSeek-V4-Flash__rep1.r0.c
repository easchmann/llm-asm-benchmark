```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    // A is n x n, row-major.
    // For each element (i,j): A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    for (long i = 0; i < n; ++i) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        long row_offset = i * n;
        for (long j = 0; j < n; ++j) {
            A[row_offset + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    // Step 2: x = x + beta * A^T * y + z
    // A^T means A[j][i] for (i,j) in A original.
    // Compute A^T * y  => for each i, sum over j of A[j][i] * y[j]
    // We'll need a temporary array to hold the result because x is updated in-place.
    // But we must use the updated A from step 1.
    double *temp_x = (double*)malloc(n * sizeof(double)); // we'll use VLA? n is runtime, but C11 supports VLA if compiler supports? better use malloc but we can't include stdlib? We can't include other headers. But we can avoid temp by updating x after computing all? Since x is also output, we need to compute new x using old x, beta, A^T, y, z. If we update x in-place element by element, we need original A^T*y values. We can compute into a variable instead of array? For each i, compute sum over j of A[j*n + i] * y[j] first, then update x[i] = x[i] + beta*sum + z[i]. That works if we loop i and for each i compute sum. That's fine.
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            // A is row-major, so A[j*n + i] is element (j,i) = (A^T)_{i,j}
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum + z[i];
    }

    // Step 3: w = w + alpha * A * x
    // x here is the updated x from step 2.
    // A is the updated A from step 1.
    // Compute A * x: for each i, sum over j of A[i*n + j] * x[j]
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        long row_offset = i * n;
        for (long j = 0; j < n; ++j) {
            sum += A[row_offset + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
