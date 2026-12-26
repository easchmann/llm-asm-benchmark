/*
 * scal: scale a vector in place.
 *
 * Computes x = a * x, where a is a scalar and x is a vector of length n.
 *
 * Plain C11, no SIMD intrinsics or inline assembly. The loop is written
 * so that gcc's auto-vectorizer can do its job well at -O2/-O3.
 */

void scal(long n, double a, double *x)
{
    long i = 0;

    /* Handle the tail first so the main loop is a multiple of 4. */
    long rem = n & 3L;
    for (; i < rem; ++i)
        x[i] = a * x[i];

    /* Main loop, unrolled by 4. */
    for (; i < n; i += 4) {
        x[i]     = a * x[i];
        x[i + 1] = a * x[i + 1];
        x[i + 2] = a * x[i + 2];
        x[i + 3] = a * x[i + 3];
    }
}
