/*
 * trmv: y = L * x
 *
 * L is an n x n lower-triangular matrix (diagonal included) stored row-major:
 * element (i, j) lives at L[i*n + j], valid only for j <= i.  Entries above the
 * diagonal are ignored.  x and y hold n elements; y is written only.
 *
 * Implementation notes:
 *   - The row is streamed sequentially (good for the cache/hardware prefetcher)
 *     while x is read as a growing prefix.
 *   - The dot product is split into four independent accumulator chains.  Each
 *     chain is a legal reordering-free reduction of its own sub-sequence, so the
 *     compiler is free to pack the four consecutive multiply-accumulates into
 *     vector operations without any assumption about floating point
 *     reassociation.  This removes the serial dependency chain on a single
 *     accumulator and lets gcc's SLP/loop vectorizer build 2/4/8-wide
 *     multiply-accumulate code; no intrinsics or inline assembly are used.
 *   - The tail (at most 3 elements) is handled by a plain scalar loop.
 */

void trmv(long n, const double *L, const double *x, double *y)
{
    const double *restrict a  = L;   /* current row of L              */
    const double *restrict vx = x;   /* input vector                  */
    double       *restrict out = y;  /* output vector                 */
    long i;

    if (n <= 0) {
        return;
    }

    for (i = 0; i < n; ++i, a += n) {
        const long m   = i + 1;      /* number of terms in this row   */
        const long lim = m & ~3L;    /* largest multiple of 4 <= m    */
        long j = 0;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        double s;

        for (; j < lim; j += 4) {
            s0 += a[j + 0] * vx[j + 0];
            s1 += a[j + 1] * vx[j + 1];
            s2 += a[j + 2] * vx[j + 2];
            s3 += a[j + 3] * vx[j + 3];
        }

        s = (s0 + s1) + (s2 + s3);

        for (; j < m; ++j) {
            s += a[j] * vx[j];
        }

        out[i] = s;
    }
}
