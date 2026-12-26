/* axpy: y = a*x + y  for vectors of length n
 *
 *   void axpy(long n, double a, const double *x, double *y);
 *
 * x and y hold n doubles each, do not overlap, and y is read and written.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* Local restrict-qualified views: the caller guarantees x and y do not
     * overlap, so the compiler may assume no aliasing between them and may
     * freely vectorize / unroll the loop below.  The function definition
     * keeps exactly the required signature. */
    const double *__restrict px = x;
    double       *__restrict py = y;

    long i = 0L;

    /* Main loop, unrolled by 4 so the optimizer sees independent operations
     * and can use packed SIMD instructions when it decides to. */
    for (; i + 3L < n; i += 4L) {
        py[i]       = a * px[i]       + py[i];
        py[i + 1L]  = a * px[i + 1L]  + py[i + 1L];
        py[i + 2L]  = a * px[i + 2L]  + py[i + 2L];
        py[i + 3L]  = a * px[i + 3L]  + py[i + 3L];
    }

    /* Tail for the remaining 0..3 elements. */
    for (; i < n; ++i) {
        py[i] = a * px[i] + py[i];
    }
}
