#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B) {
    long i, j, k, t;
    long idx, idx_up, idx_down, idx_left, idx_right, idx_front, idx_back;

    // Offset for interior region: skip first plane (i=0) and last plane (i=n-1)
    // but we'll iterate inside loops directly.

    for (t = 0; t < tsteps; t++) {
        // Step 1: compute B from A
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                for (k = 1; k < n-1; k++) {
                    idx = (i*n + j)*n + k;
                    // D_i A
                    idx_up = ((i+1)*n + j)*n + k;
                    idx_down = ((i-1)*n + j)*n + k;
                    // D_j A
                    idx_left = (i*n + (j-1))*n + k;
                    idx_right = (i*n + (j+1))*n + k;
                    // D_k A
                    idx_front = (i*n + j)*n + (k-1);
                    idx_back = (i*n + j)*n + (k+1);

                    B[idx] = A[idx] + 0.125 * (
                        (A[idx_up] - 2.0*A[idx] + A[idx_down]) +
                        (A[idx_left] - 2.0*A[idx] + A[idx_right]) +
                        (A[idx_front] - 2.0*A[idx] + A[idx_back])
                    );
                }
            }
        }

        // Step 2: compute A from B (same stencil, but read B, write A)
        for (i = 1; i < n-1; i++) {
            for (j = 1; j < n-1; j++) {
                for (k = 1; k < n-1; k++) {
                    idx = (i*n + j)*n + k;
                    // D_i B
                    idx_up = ((i+1)*n + j)*n + k;
                    idx_down = ((i-1)*n + j)*n + k;
                    // D_j B
                    idx_left = (i*n + (j-1))*n + k;
                    idx_right = (i*n + (j+1))*n + k;
                    // D_k B
                    idx_front = (i*n + j)*n + (k-1);
                    idx_back = (i*n + j)*n + (k+1);

                    A[idx] = B[idx] + 0.125 * (
                        (B[idx_up] - 2.0*B[idx] + B[idx_down]) +
                        (B[idx_left] - 2.0*B[idx] + B[idx_right]) +
                        (B[idx_front] - 2.0*B[idx] + B[idx_back])
                    );
                }
            }
        }
    }
}
