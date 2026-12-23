/* jacobi1d -- two half-steps of a 3-point Jacobi stencil per time step.
 *
 *   for t = 1..tsteps:
 *       B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *       A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * Elements 0 and n-1 of both arrays are boundary values and are never written.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B are known not to overlap; the restrict copies let the compiler
       prove the loads in one loop are independent of the stores in that loop. */
    double *restrict a = A;
    double *restrict b = B;
    const long lim = n - 1;   /* exclusive upper bound of the interior range */
    long t, i;

    if (tsteps < 1 || n < 3) return;

    for (t = 0; t < tsteps; ++t) {

        /* half step: read A, write B  (A is untouched here) */
        for (i = 1; i < lim; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* half step: read B, write A  (B is untouched here) */
        for (i = 1; i < lim; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
