/*
 * jacobi1d: tsteps iterations of a 3-point Jacobi stencil on 1D data.
 *
 * Each time step performs:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * The local restrict-qualified pointers express the (guaranteed by the
 * caller) fact that A and B do not overlap, allowing the compiler to
 * vectorize the inner loops. Signature is unchanged.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }
        for (long i = 1; i < n - 1; i++) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
