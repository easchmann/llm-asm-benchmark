/* ---------------------------------------------------------------------------
 * heat3d(tsteps, n, A, B) -- 3-D heat equation, PolyBench style.
 *
 * A and B hold n x n n arrays of doubles laid out with the last index
 * contiguous: element (i,j,k) lives at ((i*n + j)*n + k).  Only the interior
 * (1 <= i,j,k <= n-2) is updated, the boundaries of both arrays are left
 * untouched.
 *
 * The inner most loop carries literally the formula given in the
 * specification, so the produced values are bit-for-bit identical to the
 * plain triple loop.  The surrounding loops are blocked in order to re-use
 * the (i-1,i,i+1) planes and the (j-1,j,j+1) rows from cache while the
 * k-loop runs contiguously and vectorises.
 * ------------------------------------------------------------------------- */

static void heat_sweep(const double * restrict src,
                       double * restrict dst,
                       long n,
                       long ti,
                       long tj)
{
    const long n1 = n - 1;          /* k runs 1 .. n-2, i.e. k < n1 */
    const long nn = n * n;

    /* Number of tiles needed to cover the interior (1 .. n-2) in i and j. */
    const long nbi  = (n - 2 + ti - 1) / ti;
    const long nbj  = (n - 2 + tj - 1) / tj;
    const long nblk = nbi * nbj;

#ifdef _OPENMP
# pragma omp for schedule(dynamic, 1)
#endif
    for (long blk = 0; blk < nblk; blk++) {
        const long ib = 1 + (blk / nbj) * ti;
        const long jb = 1 + (blk % nbj) * tj;
        long imax = ib + ti;
        long jmax = jb + tj;
        if (imax > n1) imax = n1;
        if (jmax > n1) jmax = n1;

        for (long i = ib; i < imax; i++) {
            const double * restrict pm = src + (i - 1) * nn;
            const double * restrict p0 = src + i * nn;
            const double * restrict pp = src + (i + 1) * nn;
            double * restrict pd = dst + i * nn;

            for (long j = jb; j < jmax; j++) {
                const double * restrict im = pm + j * n;
                const double * restrict ic = p0 + j * n;
                const double * restrict ip = pp + j * n;
                const double * restrict jm = p0 + (j - 1) * n;
                const double * restrict jp = p0 + (j + 1) * n;
                double * restrict out = pd + j * n;

# pragma GCC ivdep
                for (long k = 1; k < n1; k++) {
                    const double cur = ic[k];

                    out[k] = 0.125 * (ip[k] - 2.0 * cur + im[k])
                           + 0.125 * (jp[k] - 2.0 * cur + jm[k])
                           + 0.125 * (ic[k + 1] - 2.0 * cur + ic[k - 1])
                           + cur;
                }
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* Tile size choice: one (i,j)-tile touches roughly (t+2)*(t+2)*n doubles
       of the source array, so t is picked such that this stays around 1 MB.
       The tile is then fetched only once per sweep instead of two extra
       times (it also makes the j-rows of the i-neighbouring planes stay
       in cache). */
    const long budget = 131072;          /* doubles, ~1 MB */
    long q = budget / n;
    if (q < 16) q = 16;

    long s = 1;
    while ((s + 1) * (s + 1) <= q) s++;
    long t = s - 2;
    if (t > n - 2) t = n - 2;
    if (t < 1)   t = 1;

    /* Start a thread team only if the problem is worth the overhead. */
    const double work = (double)n * (double)n * (double)n * (double)tsteps;

#ifdef _OPENMP
# pragma omp parallel if(work >= 1.0e6)
#endif
    {
        for (long it = 0; it < tsteps; it++) {
            heat_sweep(A, B, n, t, t);
            heat_sweep(B, A, n, t, t);
        }
    }
}
