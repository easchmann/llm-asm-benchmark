/* spmv.c
 *
 * y = A*x  where A is a sparse matrix stored in CSR format.
 *
 * Optimisations:
 *   - Row pointers are loaded once, outside the inner loop; the inner loop is
 *     dimensioned by the row length so the loop bound is a cheap local test.
 *   - Empty rows and rows with a single nonzero are taken on a dedicated path
 *     (very cheap and very common, e.g. for diagonal-like matrices).
 *   - The inner loop is manually unrolled by four and uses four independent
 *     partial accumulators.  This keeps four short FP dependency chains instead
 *     of one long one and gives the out-of-order engine many independent (and
 *     in particular gather-like) loads to work with, which is what hides the
 *     latency of x[col[k]].
 *   - For long rows the (pseudo-randomly addressed) elements of x are software
 *     prefetched some nonzeros ahead; short rows are not touched by prefetching
 *     at all.
 *   - The array pointers are carried in restrict-qualified local pointers: the
 *     arrays are guaranteed not to overlap, so the compiler may assume the same
 *     and freely interleave loads and stores.
 *
 * Note: the four partial sums are combined as (s0+s1)+(s2+s3), so the result is
 * mathematically identical to the reference loop and only differs by floating
 * point summation order (a few ulps at worst).
 *
 * No libraries are needed; nothing here is non-standard except the guarded
 * __builtin_prefetch/__builtin_expect helpers of GCC.
 */

#if defined(__GNUC__)
#  define SP_PREFETCH(p) __builtin_prefetch((const void *)(p), 0, 3)
#else
#  define SP_PREFETCH(p) ((void)(p))
#endif

#define SP_PF_DIST    32   /* prefetch distance, in nonzeros ahead */
#define SP_PF_THRESH  64   /* only prefetch rows long enough to benefit */

void spmv(long nrows, long ncols,
          const long *rowptr, const long *col, const double *val,
          const double *x, double *y)
{
    const long   *restrict rp = rowptr;
    const long   *restrict ci = col;
    const double *restrict av = val;
    const double *restrict xv = x;
    double       *restrict yv = y;

    (void)ncols;                     /* ncols is only needed for validation */

    for (long i = 0; i < nrows; ++i) {
        const long k0 = rp[i];
        const long k1 = rp[i + 1];
        const long n  = k1 - k0;

        /* ---- empty row ------------------------------------------------ */
        if (n <= 0) {
            yv[i] = 0.0;
            continue;
        }

        /* ---- single nonzero row --------------------------------------- */
        if (n == 1) {
            yv[i] = av[k0] * xv[ci[k0]];
            continue;
        }

        const double *vk = av + k0;
        const long   *ck = ci + k0;
        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
        long k = 0;

        /* ---- long rows: prefetch the scattered x elements ------------- */
        if (n >= SP_PF_THRESH) {
            const long lim = n - SP_PF_DIST;

            for (; k + 3 < lim; k += 4) {
                const long c0 = ck[k],       c1 = ck[k + 1];
                const long c2 = ck[k + 2],   c3 = ck[k + 3];

                SP_PREFETCH(xv + ck[k + SP_PF_DIST + 0]);
                SP_PREFETCH(xv + ck[k + SP_PF_DIST + 1]);
                SP_PREFETCH(xv + ck[k + SP_PF_DIST + 2]);
                SP_PREFETCH(xv + ck[k + SP_PF_DIST + 3]);

                s0 += vk[k]       * xv[c0];
                s1 += vk[k + 1]   * xv[c1];
                s2 += vk[k + 2]   * xv[c2];
                s3 += vk[k + 3]   * xv[c3];
            }

            for (; k < lim; ++k) {
                SP_PREFETCH(xv + ck[k + SP_PF_DIST]);
                s0 += vk[k] * xv[ck[k]];
            }
        }

        /* ---- unrolled main loop --------------------------------------- */
        for (; k + 3 < n; k += 4) {
            s0 += vk[k]       * xv[ck[k]];
            s1 += vk[k + 1]   * xv[ck[k + 1]];
            s2 += vk[k + 2]   * xv[ck[k + 2]];
            s3 += vk[k + 3]   * xv[ck[k + 3]];
        }

        /* ---- row tail (0..3 nonzeros) --------------------------------- */
        for (; k < n; ++k) {
            s0 += vk[k] * xv[ck[k]];
        }

        yv[i] = (s0 + s1) + (s2 + s3);
    }
}
