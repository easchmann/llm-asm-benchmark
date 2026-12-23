/* bicg :
 *   q = A  * p      (A is n x m, row-major: A[i*m + j] is element (i, j))
 *   s = A^T * r
 *
 * Sizes m, n are runtime arguments (both >= 1).
 * s (m) and p (m) ; q (n) and r (n).  s and q are outputs only.
 * The five arrays are guaranteed to be mutually non-overlapping.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    /* Local restrict copies: allowed because the arrays are disjoint.
     * All accesses below go through these copies, so the contract holds. */
    const double * const restrict Am = A;
    double       * const restrict Sm = s;
    double       * const restrict Qm = q;
    const double * const restrict Pm = p;
    const double * const restrict Rm = r;

    const double *row;
    long i, j;

    /* s = 0  (contents of s are undefined on entry) */
    for (j = 0; j < m; ++j) {
        Sm[j] = 0.0;
    }

    /* Single pass over A computing both products.
     *
     * For q[i] the inner sum runs over j = 0 .. m-1 in order;
     * for s[j] the accumulator is updated once per row i = 0 .. n-1 in
     * order.  Both therefore use the natural summation order. */
    row = Am;
    for (i = 0; i < n; ++i) {
        const double ri = Rm[i];
        double acc = 0.0;

        for (j = 0; j < m; ++j) {
            const double a = row[j];
            acc   += a * Pm[j];
            Sm[j] += a * ri;
        }

        Qm[i] = acc;
        row += m;
    }
}
