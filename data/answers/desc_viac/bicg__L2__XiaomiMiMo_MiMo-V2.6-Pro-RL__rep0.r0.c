/*
 * bicg - biconjugate gradient kernel.
 *
 *   s = A^T * r      (s, p have m elements;  A is n x m, row-major)
 *   q = A   * p      (q, r have n elements)
 *
 * A[i*m + j] is element (i, j) of the n x m matrix A.
 * s and q are outputs only, so their contents before the call do not matter.
 */

void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)
{
    double * restrict s_out = s;
    double * restrict q_out = q;
    const double * restrict a_in = A;
    const double * restrict p_in = p;
    const double * restrict r_in = r;

    long i, j;

    /* s is written by accumulation: start it at zero. */
    for (j = 0; j < m; ++j) {
        s_out[j] = 0.0;
    }

    /*
     * For every row i of A the row is touched twice:
     *   - once as the dot product with p that yields q[i]
     *   - once as an axpy with r[i] that accumulates into s
     * The second pass on the row hits cache, and both inner loops are unit
     * stride on every array involved, so they vectorize well.
     */
    for (i = 0; i < n; ++i) {
        const double *row = a_in + i * m;
        const double ri = r_in[i];
        double acc = 0.0;

        for (j = 0; j < m; ++j) {
            acc += row[j] * p_in[j];
        }
        q_out[i] = acc;

        for (j = 0; j < m; ++j) {
            s_out[j] += row[j] * ri;
        }
    }
}
