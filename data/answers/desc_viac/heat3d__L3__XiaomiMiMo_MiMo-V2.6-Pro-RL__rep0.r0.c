/*
 * heat3d.c
 *
 * 3-D heat / Jacobi stencil:  B = A + 0.125 * (d2/dx2 + d2/dy2 + d2/dz2) of A
 *
 * Array layout: element (i, j, k) of an n x n x n array is at index
 *                       (i*n + j)*n + k
 * i.e. k is the fastest running index.  A and B never overlap, and the
 * boundary planes of both arrays are frozen for the whole run.
 */

/* One sweep: writes dst from src at every interior point, leaves the
 * boundary of dst alone.  src is only read, so src and dst must not
 * overlap (which is guaranteed for A and B). */
static void heat3d_sweep(double * restrict dst,
                         const double * restrict src,
                         long n)
{
    const long ss  = n * n;       /* stride between successive i-planes */
    const long sr  = n;           /* stride between successive j-rows   */
    const long lim = n - 1L;      /* k < lim, j < lim, i < lim          */
    long i, j;

    for (i = 1; i < lim; ++i) {
        const double *spl = src + i * ss;
        double       *dpl = dst + i * ss;

        for (j = 1; j < lim; ++j) {
            const double *s = spl + j * sr;
            double       *d = dpl + j * sr;
            long k;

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
    double *src = A;
    double *dst = B;
    long t;

    if (n < 3L) {
        return;               /* no interior points, nothing to do */
    }

    for (t = 0; t < tsteps; ++t) {
        double *tmp;

        /* A -> B */
        heat3d_sweep(dst, src, n);
        tmp = src;
        src = dst;            /* B -> A on the next call */
        dst = tmp;
    }
}
