/*
 * bicg() - BiCG kernel.
 *
 *   for (i = 0; i < m; i++) s[i] = 0.0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0.0;
 *       for (j = 0; j < m; j++) {
 *           s[j] = s[j] + r[i] * A[i * m + j];
 *           q[i] = q[i] + A[i * m + j] * p[j];
 *       }
 *   }
 *
 * A is the n x m matrix stored row-major, i.e. A[i*m + j] is element (i, j).
 * s and p hold m elements, q and r hold n elements.  s and q are written,
 * A, p and r are only read, and no two arrays overlap.
 *
 * The two products (q = A*p and s = A^T*r) are computed per row, and the
 * traversal is split into blocks of consecutive columns.  This does not
 * change the order of the floating point operations of the reference loop
 * nest:
 *   - for a fixed row i the column index runs upwards in both traversals,
 *     so q[i] accumulates the terms A[i][j]*p[j] in exactly the same order;
 *   - s[j] receives the contributions r[i]*A[i][j] with increasing i,
 *     exactly as in the reference.
 * The results are therefore bit-for-bit identical.
 *
 * Why the split:
 *   - the update of s has no loop-carried dependency inside the row, so it
 *     is a plain vectorizable axpy-like kernel; only the dot product for
 *     q[i] remains scalar (it is a floating point reduction);
 *   - the column blocks are small enough (512 doubles) that the touched
 *     pieces of the row, of p and of s stay in the L1 cache between the two
 *     traversals, so every element of A is still fetched from memory only
 *     once;
 *   - the accumulated value of q[i] and the row base pointer are kept in
 *     registers across the whole row.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /* Local aliases with restrict: the arrays are guaranteed not to overlap,
       but the function signature is kept exactly as specified.  This lets the
       compiler vectorize the s update without run-time alias checks. */
    const double * restrict a  = A;
    const double * restrict pp = p;
    const double * restrict rr = r;
    double       * restrict ss = s;
    double       * restrict qq = q;

    const double *row;
    double ri, qi;
    long i, j, k;

    for (j = 0; j < m; ++j)
        ss[j] = 0.0;

    for (i = 0; i < n; ++i) {
        row = a + i * m;     /* base of row i, valid for m entries */
        ri  = rr[i];
        qi  = 0.0;

        j = 0;
        while (j < m) {
            long end = j + 512;
            if (end > m)
                end = m;

            /* q[i] += row[k] * p[k]            (scalar reduction) */
            for (k = j; k < end; ++k)
                qi = qi + row[k] * pp[k];

            /* s[k] += r[i] * row[k]            (vectorizable) */
            for (k = j; k < end; ++k)
                ss[k] = ss[k] + ri * row[k];

            j = end;
        }

        qq[i] = qi;
    }
}
