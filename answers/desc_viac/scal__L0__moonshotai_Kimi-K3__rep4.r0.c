/* scal: multiply each element of x by a, in place.
 *
 * void scal(long n, double a, double *x)
 *   x has n elements (n >= 1); x is input and output.
 *   Computes x[i] = a * x[i] for i = 0 .. n-1.
 *
 * Plain C11, no inline assembly, no SIMD intrinsics.
 */

void scal(long n, double a, double *x)
{
    for (long i = 0; i < n; i++)
        x[i] = a * x[i];
}
