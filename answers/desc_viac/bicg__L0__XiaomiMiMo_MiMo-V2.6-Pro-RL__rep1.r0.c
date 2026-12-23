void bicg(long m, long n,
          const double * restrict A,
          double * restrict s,
          double * restrict q,
          const double * restrict p,
          const double * restrict r)
{
    long i, j;

    /* s = A^T * r, q = A * p  (A is n x m, row-major) */

    for (j = 0; j < m; ++j) {
        s[j] = 0.0;
    }

    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * m;   /* row i of A */
        const double *pj = p;
        const double  ri = r[i];
        double qi = 0.0;

        for (j = 0; j < m; ++j) {
            double a = Ai[j];

            s[j] = s[j] + ri * a;   /* accumulate A^T r (row order preserved) */
            qi   = qi   + a * pj[j]; /* row dot product (j order preserved) */
        }

        q[i] = qi;
    }
}
