#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    for (long i = 0; i < n; ++i) {
        double u1_i = u1[i];
        double u2_i = u2[i];
        for (long j = 0; j < n; ++j) {
            A[i*n + j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }
    
    // Step 2: Compute A^T * y and update x = x + beta * A^T * y + z
    // We cannot use malloc; use a fixed-size VLA (C99) but n is runtime. 
    // However, VLA is allowed in C11 if the compiler supports it (gcc does). 
    // To be safe and avoid extra includes, we'll compute A^T*y on the fly in a single loop.
    // We'll first compute the vector t = A^T * y, but we need to store it. 
    // Since we cannot allocate memory dynamically (to avoid needing stdlib), 
    // we can use a variable-length array, but that requires C99. 
    // The problem says C11, and gcc supports VLA as an extension, but to be standard-compliant 
    // we would need to allocate memory. However the instruction says "from the standard library, 
    // include only <math.h> if you need it", so we cannot include <stdlib.h> for malloc. 
    // Therefore, we must avoid dynamic allocation. We can compute and update x in a different order.
    
    // We can express: x_new = x + beta * A^T * y + z 
    // Let's compute A^T * y vector first using a temporary array. But to avoid dynamic allocation, 
    // we can use a VLA. We'll assume VLA is allowed (gcc supports it). 
    // But the feedback said malloc/free were undeclared; we omitted stdlib.h. 
    // So let's use a VLA instead. C11 does not require VLA support, but gcc has it. 
    // To be strictly C11 without VLA, we'd need heap allocation, but that requires stdlib. 
    // Since the instruction only allows math.h, we'll use a VLA assuming gcc supports it.
    
    // Option 1: Use VLA
    double t[n];
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[j*n + i] * y[j];
        }
        t[i] = sum;
    }
    for (long i = 0; i < n; ++i) {
        x[i] = x[i] + beta * t[i] + z[i];
    }
    
    // Step 3: Compute A * x (using updated x) and update w = w + alpha * A * x
    // Again need a temporary vector for A*x; use VLA.
    double s[n];
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i*n + j] * x[j];
        }
        s[i] = sum;
    }
    for (long i = 0; i < n; ++i) {
        w[i] += alpha * s[i];
    }
}
