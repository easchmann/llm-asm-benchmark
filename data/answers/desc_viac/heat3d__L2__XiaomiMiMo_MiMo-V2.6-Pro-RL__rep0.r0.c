/*
 * heat3d -- explicit 3-D heat equation stencil with double buffering.
 *
 * Memory layout: for an n x n x n array, element (i, j, k) resides at
 * offset (i*n + j)*n + k, i.e. the last index runs fastest.
 *
 * For each time step two identical updates are performed on the interior
 * points 1 <= i, j, k <= n-2:
 *
 *     B = A + 0.125 * ( (A[i+1] - 2*A[i] + A[i-1])
 *                     + (A[j+1] - 2*A[j] + A[j-1])
 *                     + (A[k+1] - 2*A[k] + A[k-1]) )
 *
 *     A = B + 0.125 * ( (B[i+1] - 2*B[i] + B[i-1])
 *                     + (B[j+1] - 2*B[j] + B[j-1])
 *                     + (B[k+1] - 2*B[k] + B[k-1]) )
 *
 * Boundary elements of both arrays are never written and therefore keep
 * their initial values.  The three accesses along k are contiguous in
 * memory and the sweeps stream through the arrays in that order, so the
 * compiler can vectorize the innermost loop.  No standard headers are
 * required.
 */

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* Local non-aliasing copies: A and B do not overlap. */
    double * const restrict a = A;
    double * const restrict b = B;

    const long nm1 = n - 1;      /* first index that is NOT interior */
    const long n2  = n * n;      /* offset between consecutive i-planes */

    for (long t = 0; t < tsteps; ++t) {

        /* ---------- sweep 1: read A, write B ---------- */
        for (long i = 1; i < nm1; ++i) {
            const double * const restrict s_m = a + (i - 1) * n2;
            const double * const restrict s_0 = a + i       * n2;
            const double * const restrict s_p = a + (i + 1) * n2;
            double       * const restrict d_0 = b + i       * n2;

            for (long j = 1; j < nm1; ++j) {
                const double * const restrict r_m = s_m + j * n;
                const double * const restrict r_0 = s_0 + j * n;
                const double * const restrict r_p = s_p + j * n;
                double       * const restrict q   = d_0 + j * n;

                for (long k = 1; k < nm1; ++k) {
                    const double c = r_0[k];
                    const double lap =
                        r_p[k]        - 2.0 * c + r_m[k] +
                        r_0[k + n]    - 2.0 * c + r_0[k - n] +
                        r_0[k + 1]    - 2.0 * c + r_0[k - 1];
                    q[k] = c + 0.125 * lap;
                }
            }
        }

        /* ---------- sweep 2: read B, write A ---------- */
        for (long i = 1; i < nm1; ++i) {
            const double * const restrict s_m = b + (i - 1) * n2;
            const double * const restrict s_0 = b + i       * n2;
            const double * const restrict s_p = b + (i + 1) * n2;
            double       * const restrict d_0 = a + i       * n2;

            for (long j = 1; j < nm1; ++j) {
                const double * const restrict r_m = s_m + j * n;
                const double * const restrict r_0 = s_0 + j * n;
                const double * const restrict r_p = s_p + j * n;
                double       * const restrict q   = d_0 + j * n;

                for (long k = 1; k < nm1; ++k) {
                    const double c = r_0[k];
                    const double lap =
                        r_p[k]        - 2.0 * c + r_m[k] +
                        r_0[k + n]    - 2.0 * c + r_0[k - n] +
                        r_0[k + 1]    - 2.0 * c + r_0[k - 1];
                    q[k] = c + 0.125 * lap;
                }
            }
        }
    }
}
