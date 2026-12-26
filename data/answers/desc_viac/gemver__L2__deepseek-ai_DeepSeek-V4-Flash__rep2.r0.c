```c
#include <math.h>

void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z) {
    long i, j;
    
    // Step 1: A = A + u1 * v1^T + u2 * v2^T
    for (i = 0; i < n; i++) {
        for (j = 0; j < n; j++) {
            A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j];
        }
    }
    
    // Step 2: x = x + beta * A^T * y + z
    // We need to compute A^T * y. Since A is stored row-major, 
    // element (i,j) is A[i*n+j], so (A^T*y)_i = sum_j A[j*n+i] * y[j]
    // We'll compute a temporary vector for the A^T*y result.
    // Since no overlap, we can compute into a temp array on stack (for small n) or allocate.
    // For simplicity, we'll use a VLA (C99/C11) but since n is runtime, 
    // we can use malloc-free with alloca? But we are restricted to only math.h, 
    // so no stdlib. However, we can use a fixed-size stack array if n is known? 
    // No, n is runtime. We could also write directly but we need the old x values 
    // to update correctly. We'll just write x in place using an intermediate 
    // computation because the loop uses A which is already updated, and x is used 
    // in the update. But we must compute all new x[i] first, then write. 
    // We'll use a VLA (variable length array) which is allowed in C11 as a 
    // compiler extension (GCC supports it), but strictly C11 does not require 
    // VLAs? Actually C11 supports VLAs as optional. GCC supports them. 
    // To be safe with plain C11 and only math.h, we can allocate a temporary 
    // array using the stack via _alloca? That's not standard. 
    // The problem says "Do not use inline assembly or SIMD intrinsics." 
    // It does not forbid using standard C features like alloca? But alloca is not standard. 
    // However, since we cannot include stdlib.h for malloc, we must use a different approach.
    // We can compute the result for A^T * y into a separate array that we 
    // can create by declaring a double temp[n] if n is a VLA. GCC supports this.
    // Let's use a VLA.
    {
        double temp[n]; // VLA - GCC supports it. C11 optional but commonly available.
        for (i = 0; i < n; i++) {
            double sum = 0.0;
            for (j = 0; j < n; j++) {
                sum += A[j*n + i] * y[j]; // A^T (i,j) = A(j,i)
            }
            temp[i] = sum;
        }
        for (i = 0; i < n; i++) {
            x[i] = x[i] + beta * temp[i] + z[i];
        }
    }
    
    // Step 3: w = w + alpha * A * x
    // Here A is the updated A, and x is the updated x from step 2.
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i*n + j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
