/* 3D heat equation stencil: explicit time stepping with two arrays.
 * Updates interior points only; boundaries remain fixed.
 * Memory layout: (i, j, k) -> index (i*n + j)*n + k, k fastest. */

void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    for (long step = 0; step < tsteps; step++) {
        /* B = A + 0.125 * (D_i A + D_j A + D_k A) */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (long j = 1; j < n - 1; j++) {
                long j_n = j * n;
                long jp1_n = (j + 1) * n;
                long jm1_n = (j - 1) * n;
                long base = i_n2 + j_n;
                long base_ip1 = ip1_n2 + j_n;
                long base_im1 = im1_n2 + j_n;
                long base_jp1 = i_n2 + jp1_n;
                long base_jm1 = i_n2 + jm1_n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double a = A[idx];
                    double laplacian = (A[base_ip1 + k] - 2.0 * a + A[base_im1 + k])
                                     + (A[base_jp1 + k] - 2.0 * a + A[base_jm1 + k])
                                     + (A[idx + 1] - 2.0 * a + A[idx - 1]);
                    B[idx] = a + 0.125 * laplacian;
                }
            }
        }

        /* A = B + 0.125 * (D_i B + D_j B + D_k B) */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            long ip1_n2 = (i + 1) * n2;
            long im1_n2 = (i - 1) * n2;
            for (long j = 1; j < n - 1; j++) {
                long j_n = j * n;
                long jp1_n = (j + 1) * n;
                long jm1_n = (j - 1) * n;
                long base = i_n2 + j_n;
                long base_ip1 = ip1_n2 + j_n;
                long base_im1 = im1_n2 + j_n;
                long base_jp1 = i_n2 + jp1_n;
                long base_jm1 = i_n2 + jm1_n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double b = B[idx];
                    double laplacian = (B[base_ip1 + k] - 2.0 * b + B[base_im1 + k])
                                     + (B[base_jp1 + k] - 2.0 * b + B[base_jm1 + k])
                                     + (B[idx + 1] - 2.0 * b + B[idx - 1]);
                    A[idx] = b + 0.125 * laplacian;
                }
            }
        }
    }
}
