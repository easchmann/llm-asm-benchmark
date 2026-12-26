/*
 * heat3d.c -- 3-D heat diffusion with a 7-point stencil, double-buffered.
 *
 * A and B are n x n x n arrays stored with the last index fastest:
 * element (i, j, k) is at index ((i * n) + j) * n + k.
 *
 * Each time step computes the interior of B from A and then the
 * interior of A from B.  Boundary planes of both arrays are never
 * written and keep their initial values.
 *
 * Plain C11; no standard library facilities are required.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* A and B are guaranteed not to overlap. */
    double *restrict a = A;
    double *restrict b = B;

    const long plane = n * n;   /* number of elements in one i-slice */

    for (long t = 0; t < tsteps; t++) {

        /* B(i,j,k) <- 0.125*laplacian(A) + A */
        for (long i = 1; i < n - 1; i++) {
            const long row_ip = (i + 1) * plane;
            const long row_i  =  i      * plane;
            const long row_im = (i - 1) * plane;
            for (long j = 1; j < n - 1; j++) {
                const long col = j * n;
                const double *ac  = a + row_i  + col;  /* A(i,  j,  :) */
                const double *aip = a + row_ip + col;  /* A(i+1,j,  :) */
                const double *aim = a + row_im + col;  /* A(i-1,j,  :) */
                const double *ajp = ac + n;            /* A(i,  j+1,:) */
                const double *ajm = ac - n;            /* A(i,  j-1,:) */
                double *out = b + row_i + col;         /* B(i,  j,  :) */

                for (long k = 1; k < n - 1; k++) {
                    out[k] = 0.125 * (aip[k]    - 2.0 * ac[k] + aim[k])
                           + 0.125 * (ajp[k]    - 2.0 * ac[k] + ajm[k])
                           + 0.125 * (ac[k + 1] - 2.0 * ac[k] + ac[k - 1])
                           + ac[k];
                }
            }
        }

        /* A(i,j,k) <- 0.125*laplacian(B) + B */
        for (long i = 1; i < n - 1; i++) {
            const long row_ip = (i + 1) * plane;
            const long row_i  =  i      * plane;
            const long row_im = (i - 1) * plane;
            for (long j = 1; j < n - 1; j++) {
                const long col = j * n;
                const double *bc  = b + row_i  + col;  /* B(i,  j,  :) */
                const double *bip = b + row_ip + col;  /* B(i+1,j,  :) */
                const double *bim = b + row_im + col;  /* B(i-1,j,  :) */
                const double *bjp = bc + n;            /* B(i,  j+1,:) */
                const double *bjm = bc - n;            /* B(i,  j-1,:) */
                double *out = a + row_i + col;         /* A(i,  j,  :) */

                for (long k = 1; k < n - 1; k++) {
                    out[k] = 0.125 * (bip[k]    - 2.0 * bc[k] + bim[k])
                           + 0.125 * (bjp[k]    - 2.0 * bc[k] + bjm[k])
                           + 0.125 * (bc[k + 1] - 2.0 * bc[k] + bc[k - 1])
                           + bc[k];
                }
            }
        }
    }
}
