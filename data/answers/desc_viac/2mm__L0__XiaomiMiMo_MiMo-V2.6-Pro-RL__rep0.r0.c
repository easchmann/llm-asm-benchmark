/* ------------------------------------------------------------------
 *  mm2 - two blocked matrix multiplications
 *
 *      tmp = alpha * A * B        (ni x nk) . (nk x nj)  -> ni x nj
 *      D   = beta  * D + tmp * C  (ni x nj) . (nj * nl)  -> ni x nl
 *
 *  All operands are row-major; tmp is scratch space and D is updated
 *  in place starting from its incoming values.
 *
 *  Each GEMM is tiled in i, j and k so that the three panels
 *
 *      result panel  (ib x jb)   (tmp or D)
 *      left  panel   (ib x kb)   (A or tmp)
 *      right panel   (kb x jb)   (B or C)
 *
 *  fit comfortably in cache.  Inside a tile the loops run i -> k -> j,
 *  so the innermost loop walks the contiguous dimension and performs a
 *  simple "acc[j] += scale * row[j]" rank-1 update that the compiler can
 *  vectorise.  For every element of the result the k terms are added in
 *  increasing order, exactly as in the naive triple loop, so the outcome
 *  is identical.
 * ------------------------------------------------------------------ */

/* Column tile: keeps the innermost loop long enough to be efficient
 * while still leaving room in cache for the panels. */
static long mm2_jtile(long cols)
{
    return (cols < 64) ? cols : 64;
}

/* Inner-dimension tile. */
static long mm2_ktile(long rows)
{
    return (rows < 64) ? rows : 64;
}

/* Row tile: chosen so that (ib*jb + jb*kb + ib*kb) doubles is about
 * 192 kB of cache. */
static long mm2_itile(long rows, long jb, long kb)
{
    long ib = (24576 - jb * kb) / (jb + kb);
    if (ib > 256) ib = 256;
    if (ib < 1) ib = 1;
    if (ib > rows) ib = rows;
    return ib;
}

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* The five arrays never overlap: collect them in restrict-qualified
     * aliases so that the loops below can be vectorised without
     * run-time alias checks. */
    double * restrict tp = tmp;
    const double * restrict ap = A;
    const double * restrict bp = B;
    const double * restrict cp = C;
    double * restrict dp = D;

    long i, j, k;

    /* ---------------- tmp = alpha * A * B ------------------------- */

    for (i = 0; i < ni; ++i) {
        double *ti = tp + i * nj;
        for (j = 0; j < nj; ++j) ti[j] = 0.0;
    }
    {
        const long jb = mm2_jtile(nj);
        const long kb = mm2_ktile(nk);
        const long ib = mm2_itile(ni, jb, kb);

        for (long ii = 0; ii < ni; ii += ib) {
            const long iend = (ii + ib < ni) ? ii + ib : ni;

            for (long jj = 0; jj < nj; jj += jb) {
                const long jend = (jj + jb < nj) ? jj + jb : nj;
                const long jn = jend - jj;

                for (long kk = 0; kk < nk; kk += kb) {
                    const long kend = (kk + kb < nk) ? kk + kb : nk;

                    for (i = ii; i < iend; ++i) {
                        double *ti = tp + i * nj + jj;
                        const double *ai = ap + i * nk + kk;

                        for (k = kk; k < kend; ++k) {
                            const double a = alpha * ai[k - kk];
                            const double *bk = bp + k * nj + jj;

                            for (j = 0; j < jn; ++j)
                                ti[j] += a * bk[j];
                        }
                    }
                }
            }
        }
    }

    /* ---------------- D = beta * D + tmp * C ---------------------- */

    for (i = 0; i < ni; ++i) {
        double *di = dp + i * nl;
        for (j = 0; j < nl; ++j) di[j] *= beta;
    }
    {
        const long jb = mm2_jtile(nl);
        const long kb = mm2_ktile(nj);
        const long ib = mm2_itile(ni, jb, kb);

        for (long ii = 0; ii < ni; ii += ib) {
            const long iend = (ii + ib < ni) ? ii + ib : ni;

            for (long jj = 0; jj < nl; jj += jb) {
                const long jend = (jj + jb < nl) ? jj + jb : nl;
                const long jn = jend - jj;

                for (long kk = 0; kk < nj; kk += kb) {
                    const long kend = (kk + kb < nj) ? kk + kb : nj;

                    for (i = ii; i < iend; ++i) {
                        double *di = dp + i * nl + jj;
                        const double *ti = tp + i * nj + kk;

                        for (k = kk; k < kend; ++k) {
                            const double t = ti[k - kk];
                            const double *ck = cp + k * nl + jj;

                            for (j = 0; j < jn; ++j)
                                di[j] += t * ck[j];
                        }
                    }
                }
            }
        }
    }
}
