/*
 * heat3d.c
 *
 * Two Jacobi-style sweeps per time step over the interior of an n x n x n
 * lattice.  Element (i,j,k) is located at (i*n + j)*n + k, i.e. k runs
 * fastest, which is exactly the order of the innermost loop below.
 *
 * Only interior points (1 <= i,j,k <= n-2) are written; the boundary of
 * both A and B is untouched.  A and B are distinct (non-overlapping).
 *
 * The expression used for the update is identical to the reference one,
 * including the order of the floating point operations, so results are
 * reproduced bit for bit.
 *
 * The loops are written with plain pointer arithmetic and restricted
 * pointers so that gcc can keep the access streams hardware-prefetch
 * friendly and auto-vectorize the innermost (contiguous) k loop.
 */

static inline void sweep(const double * restrict src,
                         double * restrict dst,
                         long n)
{
    const long row   = n;
    const long plane = n * n;

    /* src/dst slices for i-1, i, i+1 (start at i = 1) */
    const double *im1 = src;
    const double *i0  = src + plane;
    const double *ip1 = src + 2 * plane;
    double       *out = dst + plane;

    for (long i = 1; i < n - 1; ++i) {
        /* rows of the current j = 1 */
        const double *bp = ip1 + row;      /* src[i+1][j  ][*] */
        const double *bm = im1 + row;      /* src[i-1][j  ][*] */
        const double *cm = i0;             /* src[i  ][j-1][*] */
        const double *cc = i0 + row;       /* src[i  ][j  ][*] */
        const double *cp = i0 + 2 * row;   /* src[i  ][j+1][*] */
        double       *o  = out + row;      /* dst[i][j][*]     */

        for (long j = 1; j < n - 1; ++j) {
            for (long k = 1; k < n - 1; ++k) {
                const double c = cc[k];
                o[k] = 0.125 * (bp[k] - 2.0 * c + bm[k])
                     + 0.125 * (cp[k] - 2.0 * c + cm[k])
                     + 0.125 * (cc[k + 1] - 2.0 * c + cc[k - 1])
                     + c;
            }
            bp += row; bm += row; cm += row; cc += row; cp += row; o += row;
        }

        im1 += plane; i0 += plane; ip1 += plane; out += plane;
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1) return;

    for (long t = 0; t < tsteps; ++t) {
        sweep(A, B, n);   /* A -> B */
        sweep(B, A, n);   /* B -> A */
    }
}
