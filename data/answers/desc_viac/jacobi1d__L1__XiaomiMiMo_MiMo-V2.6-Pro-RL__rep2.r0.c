/* jacobi1d.c
 *
 * Double-buffered 1D 3-point Jacobi relaxation:
 *
 *   repeat tsteps times:
 *       for i in [1, n-2]:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *       for i in [1, n-2]:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * A[0], A[n-1], B[0], B[n-1] are fixed boundary values and are never written.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B are documented not to overlap; restrict lets the compiler
       keep the two inner loops free of alias traffic and vectorizable. */
    double * restrict a = A;
    double * restrict b = B;

    if (n < 3 || tsteps < 1) {
        return;
    }

    const long lim = n - 1;   /* updates cover indices 1 .. n-2, i.e. i < n-1 */
    long t, i;

    for (t = 0; t < tsteps; ++t) {

        for (i = 1; i < lim; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        for (i = 1; i < lim; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
