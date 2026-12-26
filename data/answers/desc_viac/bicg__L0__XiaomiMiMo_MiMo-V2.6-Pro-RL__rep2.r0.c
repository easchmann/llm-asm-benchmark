/*
 * BiCG kernel:    q = A * p            s = A^T * r
 *
 *   A : n x m, row major (A[i][j] == A[i*m + j])
 *   p : m elements          q : n elements
 *   r : n elements          s : m elements
 *
 * A, p and r are read only, s and q are written only, and no two arrays
 * overlap.  The restrict pointers below record that fact for the compiler
 * so the inner loops can be vectorised without run-time alias checks.
 */

void bicg(long m, long n,
          const double *A, double *s, double *q,
          const double *p, const double *r)
{
    double       * restrict sp = s;
    double       * restrict qp = q;
    const double * restrict ap = A;
    const double * restrict pp = p;
    const double * restrict rp = r;

    long i, j;

    /* s is only ever accumulated into, so it has to start at zero. */
    for (j = 0; j < m; ++j) {
        sp[j] = 0.0;
    }

    /* Sweep over the rows of A in blocks, so that every block of the matrix
     * is read twice (once for A*p and once for A^T*r) while it is still in
     * cache.  256 KiB of matrix per block is a sensible compromise.
     * m >= 1, so the division below is safe. */
    long block = 262144L / (8L * m);
    if (block < 1) {
        block = 1;
    }

    for (long i0 = 0; i0 < n; i0 += block) {
        long i1 = i0 + block;
        if (i1 > n) {
            i1 = n;
        }

        /* q[i] = A[i][:] . p   (each row is a dot product) */
        for (i = i0; i < i1; ++i) {
            const double *ai = ap + i * m;

            /* Eight independent accumulators keep the pipeline full: with a
             * single accumulator the FP add latency would stall the whole
             * loop.  The partial sums are merged with a small tree at the
             * end. */
            double t0 = 0.0, t1 = 0.0, t2 = 0.0, t3 = 0.0;
            double t4 = 0.0, t5 = 0.0, t6 = 0.0, t7 = 0.0;

            for (j = 0; j + 8 <= m; j += 8) {
                t0 += ai[j + 0] * pp[j + 0];
                t1 += ai[j + 1] * pp[j + 1];
                t2 += ai[j + 2] * pp[j + 2];
                t3 += ai[j + 3] * pp[j + 3];
                t4 += ai[j + 4] * pp[j + 4];
                t5 += ai[j + 5] * pp[j + 5];
                t6 += ai[j + 6] * pp[j + 6];
                t7 += ai[j + 7] * pp[j + 7];
            }
            for (; j < m; ++j) {
                t0 += ai[j] * pp[j];
            }

            qp[i] = ((t0 + t1) + (t2 + t3)) + ((t4 + t5) + (t6 + t7));
        }

        /* s[:] += r[i] * A[i][:]  -- a plain SAXPY, independent from element
         * to element, therefore vectorised by the compiler. */
        for (i = i0; i < i1; ++i) {
            const double *ai = ap + i * m;
            const double  ri = rp[i];

            for (j = 0; j < m; ++j) {
                sp[j] += ri * ai[j];
            }
        }
    }
}
