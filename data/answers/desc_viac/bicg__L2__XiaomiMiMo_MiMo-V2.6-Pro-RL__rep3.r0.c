/*
 *  bicg.c
 *
 *  BiCG kernels:
 *
 *      s = A^T * r        (s and p have m entries)
 *      q = A   * p        (q and r have n entries)
 *
 *  A is an n x m matrix stored row-major:  A[i][j] == A[i*m + j].
 *
 *  s and q are pure outputs: they are written completely and their
 *  incoming contents are never read.  The five arrays are guaranteed
 *  not to overlap.
 *
 *  Plain C11, no external headers needed.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /*
     * Local restrict copies: the contract guarantees the arrays are
     * disjoint, so this tells the compiler it may assume independence
     * (helps alias analysis / auto-vectorisation without changing the
     * visible signature).
     */
    double * restrict sp = s;
    double * restrict qp = q;
    const double * restrict Ap = A;
    const double * restrict pp = p;
    const double * restrict rp = r;

    long i, j;

    /* s = 0 ;  it is an output only, so it must be fully initialised. */
    for (j = 0; j < m; ++j) {
        sp[j] = 0.0;
    }

    /*
     * One streaming pass over the rows of A performs both products:
     *   - a dot product of the row with p gives q[i]
     *   - a scaled copy   of the row accumulates into s
     *
     * Both accumulations run in the natural index order
     * (q[i]: j = 0 .. m-1 ; s[j]: i = 0 .. n-1), which makes the result
     * deterministic and identical to the obvious reference computation.
     */
    for (i = 0; i < n; ++i) {
        const double * Ai = Ap + i * m;
        const double   ri = rp[i];
        double qi = 0.0;

        /* q[i] = sum_j A[i][j] * p[j] */
        for (j = 0; j < m; ++j) {
            qi += Ai[j] * pp[j];
        }

        /* s[j] += r[i] * A[i][j]   (independent per j, SIMD-friendly) */
        for (j = 0; j < m; ++j) {
            sp[j] += ri * Ai[j];
        }

        qp[i] = qi;
    }
}
