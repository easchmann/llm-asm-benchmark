/* jacobi1d.c
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * A and B each hold n elements and act as both input and output. The
 * boundary elements A[0], A[n-1], B[0], B[n-1] are left untouched.
 *
 * For each of the tsteps iterations:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2   (from the old A)
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2   (from the new B)
 *
 * The two sweeps are sequential: the second one must observe the values
 * written by the first one, therefore they cannot be fused.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long t, i;
    const double third = 1.0 / 3.0;

    for (t = 0; t < tsteps; ++t) {

        /* Update the interior of B from the current contents of A.        */
        for (i = 1; i < n - 1; ++i) {
            double left   = A[i - 1];
            double center = A[i];
            double right  = A[i + 1];
            B[i] = (left + center + right) * third;
        }

        /* Update the interior of A from the freshly updated contents of B. */
        for (i = 1; i < n - 1; ++i) {
            double left   = B[i - 1];
            double center = B[i];
            double right  = B[i + 1];
            A[i] = (left + center + right) * third;
        }
    }
}
