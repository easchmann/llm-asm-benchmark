/*
 * bicg - BiCGSTAB sub kernel (transpose + direct matrix-vector products)
 *
 *   s = A^T * r      (s has m entries)
 *   q = A  * p       (q has n entries)
 *
 * A is an n x m matrix stored row-major: element (i, j) is A[i*m + j].
 * s and q are outputs only; s is fully accumulated, q is fully written.
 */

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* Local restricted views: the caller guarantees that no two of the
       arrays overlap, so the compiler may assume the independent streams
       below never alias. */
    const double * const restrict a_mat = A;
    double * const restrict s_out = s;
    double * const restrict q_out = q;
    const double * const restrict p_in = p;
    const double * const restrict r_in = r;

    long i, j;

    /* s accumulates A^T * r; its incoming contents are undefined. */
    for (j = 0; j < m; ++j) {
        s_out[j] = 0.0;
    }

    /* Single streaming pass over A: each row is read exactly once and is
       used both for q[i] = row . p  and for updating  s += r[i] * row. */
    for (i = 0; i < n; ++i) {
        const double ri = r_in[i];
        const double * const restrict row = a_mat + i * m;
        double qi = 0.0;

        for (j = 0; j < m; ++j) {
            const double aij = row[j];

            s_out[j] += ri * aij;
            qi += aij * p_in[j];
        }

        q_out[i] = qi;
    }
}
