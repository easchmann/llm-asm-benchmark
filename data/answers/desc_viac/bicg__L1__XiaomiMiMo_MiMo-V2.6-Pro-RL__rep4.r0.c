/*
 * bicg
 *
 *   A : n x m matrix, row major (A[i][j] == A[i*m + j])
 *   p : input  vector of length m
 *   r : input  vector of length n
 *   s : output vector of length m,  s = A^T * r
 *   q : output vector of length n,  q = A   * p
 */

void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    /* The five arrays are guaranteed not to overlap.  Restrict qualified
       local copies let the compiler assume this, so the loops can be turned
       into straight-line vector code without run-time alias checks. */
    const double *restrict A_ = A;
    const double *restrict p_ = p;
    const double *restrict r_ = r;
    double       *restrict s_ = s;
    double       *restrict q_ = q;

    const double *Ai;
    double q0, q1, q2, q3;
    double ri;
    long i, j;

    /* s <- 0 */
    for (j = 0; j < m; ++j) {
        s_[j] = 0.0;
    }

    Ai = A_;
    for (i = 0; i < n; ++i) {
        ri = r_[i];

        /* q[i] = sum_j A[i][j] * p[j]                 */
        /* Four independent partial sums keep the loop's multiply/add
           dependency chains short; they are combined in the end.  The
           resulting value is as accurate as a plain sequential sum. */
        q0 = q1 = q2 = q3 = 0.0;

        for (j = 0; j + 3 < m; j += 4) {
            const double *pj = p_ + j;

            q0 += Ai[j + 0] * pj[0];
            q1 += Ai[j + 1] * pj[1];
            q2 += Ai[j + 2] * pj[2];
            q3 += Ai[j + 3] * pj[3];
        }

        /* tail of the row */
        for (; j < m; ++j) {
            q0 += Ai[j] * p_[j];
        }

        q_[i] = (q0 + q1) + (q2 + q3);

        /* s[j] += r[i] * A[i][j]   -- one contiguous update of s         */
        for (j = 0; j < m; ++j) {
            s_[j] += ri * Ai[j];
        }

        Ai += m;
    }
}
