/*
 * bicg - bi-conjugate gradient kernel (PolyBench style).
 *
 *   q = A * p      :  q[i] = sum_j A[i][j] * p[j]
 *   s = A^T * r    :  s[j] = sum_i r[i] * A[i][j]
 *
 * A is row-major: A[i][j] == A[i*m + j].  s and q are output only.
 *
 * The arithmetic is performed exactly in the reference order:
 *   - for a fixed j, s[j] is updated with i = 0 .. n-1 in that order, and
 *   - for a fixed i, q[i] accumulates j = 0 .. m-1 in that order
 * (a single running scalar is carried across the column chunks, so no sum is
 * re-grouped).
 *
 * The work is executed in tiles (ROWBLK rows x COLBLK columns) purely for
 * cache locality: the column vectors s and p are then reused from cache across
 * all rows of a tiled row-chunk instead of being streamed from memory once per
 * row.  Both inner loops are plain unit-stride C loops, so the compiler's
 * auto-vectoriser can use SIMD without any intrinsics or inline assembly.
 */

#define ROWBLK 32
#define COLBLK 256

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    long i0, j0, t, j;

    /* running partial sums of q[i] for the current row chunk */
    double qacc[ROWBLK];

    /* s = 0 */
    for (j = 0; j < m; ++j)
        s[j] = 0.0;

    for (i0 = 0; i0 < n; i0 += ROWBLK) {
        long ib = n - i0;
        if (ib > ROWBLK)
            ib = ROWBLK;

        for (t = 0; t < ib; ++t)
            qacc[t] = 0.0;

        for (j0 = 0; j0 < m; j0 += COLBLK) {
            long jb = m - j0;
            if (jb > COLBLK)
                jb = COLBLK;

            /* s[j0..j0+jb) += r[i] * A[i][j0..j0+jb)   for each row i in chunk */
            for (t = 0; t < ib; ++t) {
                const double *Ai = A + (i0 + t) * m + j0;
                double *sj = s + j0;
                const double ri = r[i0 + t];
                long k;

                for (k = 0; k < jb; ++k)
                    sj[k] += ri * Ai[k];
            }

            /* q[i] += A[i][j0..j0+jb) . p[j0..j0+jb)   (running sum kept in qacc) */
            for (t = 0; t < ib; ++t) {
                const double *Ai = A + (i0 + t) * m + j0;
                const double *pj = p + j0;
                double qi = qacc[t];
                long k;

                for (k = 0; k < jb; ++k)
                    qi += Ai[k] * pj[k];

                qacc[t] = qi;
            }
        }

        for (t = 0; t < ib; ++t)
            q[i0 + t] = qacc[t];
    }
}
