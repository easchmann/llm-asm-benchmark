/*
 * heat3d.c
 *
 * 3-D Jacobi heat stencil.
 *
 * Array layout: element (i, j, k) of an n x n x n array is at index
 *                       (i*n + j)*n + k
 * i.e. k is the fastest running index.  A and B never overlap.
 *
 * One half-sweep computes, for every interior point (1 <= i,j,k <= n-2),
 *
 *   dst[i,j,k] = src[i,j,k] + 0.125 * ( d2x + d2y + d2z )
 *
 * with, e.g., d2x = src[i-1,j,k] - 2*src[i,j,k] + src[i+1,j,k], and
 * analogously along j and k.  Boundary points are never written.
 *
 * One timestep = one half-sweep A -> B followed by one half-sweep B -> A,
 * performed tsteps times.
 */

static void heat3d_sweep(double * restrict dst,
                         const double * restrict src,
                         long n)
{
    const long ss  = n * n;      /* stride between consecutive i-planes */
    const long sr  = n;          /* stride between consecutive j-rows   */
    const long lim = n - 1L;     /* i, j, k run over 1 .. n-2           */
    long i, j, k;

    for (i = 1; i < lim; ++i) {
        const double *spl = src + i * ss;
        double       *dpl = dst + i * ss;

        for (j = 1; j < lim; ++j) {
            const double *s = spl + j * sr;
            double       *d = dpl + j * sr;

            for (k = 1; k < lim; ++k) {
                double c = s[k];

                /* second differences along the three axes */
                double d2 = (s[k - ss] - 2.0 * c + s[k + ss])
                          + (s[k - sr] - 2.0 * c + s[k + sr])
                          + (s[k - 1]  - 2.0 * c + s[k + 1]);

                d[k] = c + 0.125 * d2;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    long t;

    if (n < 3L) {
        return;              /* no interior points, nothing to do */
    }

    for (t = 0; t < tsteps; ++t) {
        heat3d_sweep(B, A, n);   /* B <- f(A): interior of B updated */
        heat3d_sweep(A, B, n);   /* A <- f(B): interior of A updated */
    }
}
