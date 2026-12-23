/*
 * jacobi1d: tsteps iterations of a 3-point Jacobi sweep.
 *
 * Each sweep:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 * A and B do not overlap.  n >= 3, tsteps >= 1.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    double *__restrict__ a = A;
    double *__restrict__ b = B;
    const long last = n - 1;   /* interior loop runs while i < last */

    if (tsteps <= 0 || n < 3)
        return;

    for (long t = 0; t < tsteps; ++t) {

        /* B_i = (A_{i-1} + A_i + A_{i+1}) / 3 */
        for (long i = 1; i < last; ++i)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        /* A_i = (B_{i-1} + B_i + B_{i+1}) / 3, using the fresh B */
        for (long i = 1; i < last; ++i)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
