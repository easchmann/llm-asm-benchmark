/* bicg: compute s = A^T r  and  q = A p
 *
 * A is n x m, row-major:  A(i,j) = A[i*m + j], 0 <= i < n, 0 <= j < m.
 * s has length m, q has length n.
 */

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* The caller guarantees the arrays do not overlap; restrict-qualified
     * local copies let the compiler optimize accordingly. */
    const double *restrict a = A;
    const double *restrict pr = p;
    const double *restrict rr = r;
    double *restrict sr = s;
    double *restrict qr = q;

    /* s[j] = sum_i A[i*m+j] * r[i] */
    for (long j = 0; j < m; ++j)
        sr[j] = 0.0;

    /* One pass over A: accumulate column contribution into s and
     * row dot product into q[i]. */
    for (long i = 0; i < n; ++i) {
        const double *restrict ai = a + i * m;
        const double ri = rr[i];
        double acc = 0.0;

        for (long j = 0; j < m; ++j) {
            const double aij = ai[j];
            acc   += aij * pr[j];   /* q[i] = sum_j A(i,j) * p[j] */
            sr[j] += aij * ri;      /* s[j] = sum_i A(i,j) * r[i] */
        }

        qr[i] = acc;
    }
}
