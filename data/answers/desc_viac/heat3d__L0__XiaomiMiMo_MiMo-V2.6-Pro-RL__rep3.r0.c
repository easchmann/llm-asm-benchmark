/*
 * heat3d -- two Jacobi half-steps of the 3D heat equation.
 *
 * Layout: the element (i,j,k) of an n x n x n array X lives at
 *                       X[(i*n + j)*n + k]        (k runs fastest)
 * hence a "plane" (fixed i) occupies n*n doubles and a "row" (fixed i,j)
 * occupies n doubles.
 *
 * One timestep consists of two half-steps over the interior points
 * 1..n-2 in every direction:
 *
 *   B = 0.125*(A(i+1)-2A(i)+A(i-1))
 *       + 0.125*(A(j+1)-2A(j)+A(j-1))
 *       + 0.125*(A(k+1)-2A(k)+A(k-1)) + A(i,j,k)
 *
 *   A = same expression with A and B exchanged.
 *
 * Boundary points of both arrays are read-only constants and are never
 * written to.
 *
 * Ordering / interleaving
 * -----------------------
 * A value produced by the first half-step at plane q is only consumed when the
 * second half-step updates planes q-1, q, q+1; conversely the second half-step
 * at plane r reads first-half-step results from planes r-1, r, r+1.  The whole
 * dependency therefore collapses to the single requirement
 *
 *     "B at plane q must be written before A at plane r  whenever |q-r| <= 1".
 *
 * We exploit this to interleave the half-steps plane by plane.  A round of the
 * loop over p does
 *
 *       A  <-  B   at plane p        (needs B planes p-1, p, p+1)
 *       B  <-  A   at plane p+2      (needs A planes p+1, p+2, p+3)
 *
 * and B planes 1 and 2 are produced before the loop starts.  Then
 *
 *   * A plane p is written at round p, while the first half-step reads it in
 *     rounds p-3, p-2, p-1 (or in the pre-steps) -- always earlier;
 *   * B plane p+2 is written at round p and read in rounds p+1..p+3 -- later.
 *
 * So the results are identical to the textbook "all B, then all A" order, but
 * only a window of a few n*n planes is alive in the caches at any time, which
 * roughly halves the memory traffic for large grids.
 *
 * The inner loop is unit-stride (all neighbours differ by constant offsets
 * 0, +-1 and +-n), so it vectorises straightforwardly.  The evaluation order
 * of the floating point expression is exactly the one of the reference code,
 * hence the results are bit-identical.
 */

static inline void jacobi_plane(double *restrict dst,
                                const double *restrict src,
                                long n)
{
    const long plane = n * n;
    const double *restrict mp = src - plane;   /* (i-1, :, :) */
    const double *restrict cp = src;           /* (i  , :, :) */
    const double *restrict pp = src + plane;   /* (i+1, :, :) */
    const long jm = n - 1;
    const long km = n - 1;
    long j, k;

    for (j = 1; j < jm; ++j) {
        const double *restrict mr = mp + j * n;
        const double *restrict cr = cp + j * n;
        const double *restrict pr = pp + j * n;
        double *restrict dr = dst + j * n;

        /* j-1 : cr[k - n],  j+1 : cr[k + n],  k+-1 : cr[k +- 1] */
        for (k = 1; k < km; ++k) {
            const double ac = cr[k];
            dr[k] = 0.125 * (pr[k] - 2.0 * ac + mr[k])
                  + 0.125 * (cr[k + n] - 2.0 * ac + cr[k - n])
                  + 0.125 * (cr[k + 1] - 2.0 * ac + cr[k - 1])
                  + ac;
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;
    const long last = n - 2;        /* index of the last interior plane */
    long t, p;

    for (t = 0; t < tsteps; ++t) {

        /* first half step: B plane 1  <-  A planes 0, 1, 2 */
        jacobi_plane(B + plane, A + plane, n);

        /* first half step: B plane 2  <-  A planes 1, 2, 3 (if interior) */
        if (last >= 2)
            jacobi_plane(B + 2 * plane, A + 2 * plane, n);

        for (p = 1; p <= last; ++p) {

            /* second half step: A plane p  <-  B planes p-1, p, p+1 */
            jacobi_plane(A + p * plane, B + p * plane, n);

            /* first half step: B plane p+2  <-  A planes p+1, p+2, p+3 */
            if (p + 2 <= last)
                jacobi_plane(B + (p + 2) * plane, A + (p + 2) * plane, n);
        }
    }
}
