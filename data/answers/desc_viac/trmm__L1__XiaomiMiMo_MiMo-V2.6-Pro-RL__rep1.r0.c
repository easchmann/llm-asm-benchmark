/* trmm --  in-place left triangular matrix-matrix product.

      B(i,j) <- alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )

   A : m x m, row major, strictly lower triangular part is used (diagonal = 1)
   B : m x n, row major, read and overwritten with the result.  A and B are
       disjoint.
*/

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    /* Restricted views of the two arrays: they never overlap. */
    double * restrict Bp = B;
    const double * restrict Ap = A;

    const unsigned long lda = (unsigned long)m;
    const unsigned long ldb = (unsigned long)n;

    long i, j, k;
    long jb, jend, len, nb;

    if (m <= 0 || n <= 0)
        return;

    /*
     * Panel width in the column dimension.  Working through B one column
     * panel at a time keeps the (m x nb) panel of B in second level cache, so
     * every element of B goes to/from memory only once instead of once per
     * value of k.  The width is derived from the row count only.
     */
    nb = (long)(1048576UL / (8UL * (unsigned long)m));   /* 1 MB of panel */
    if (nb < 32)  nb = 32;
    if (nb > 256) nb = 256;
    if (nb > n)   nb = n;

    for (jb = 0; jb < n; jb += nb) {

        jend = jb + nb;
        if (jend > n) jend = n;
        len = jend - jb;

        /*
         * k is the row of B that is read while it still holds its original
         * values: row k is modified only by updates coming from rows i < k
         * (row i collects contributions from rows k > i), which is why at the
         * moment row k is read nothing has touched it yet.  Rows 0..k-1
         * already hold their partial sums.  Hence the update can be applied
         * in place, and the contributions are added in increasing order of k,
         * exactly as the formula prescribes.
         */
        for (k = 1; k < m; ++k) {
            const double * restrict Bk = Bp + (unsigned long)k * ldb + (unsigned long)jb;
            const double * restrict Ak = Ap + (unsigned long)k * lda;

            for (i = 0; i < k; ++i) {
                const double a = Ak[i];
                double * restrict Bi = Bp + (unsigned long)i * ldb + (unsigned long)jb;

                for (j = 0; j < len; ++j)
                    Bi[j] += a * Bk[j];
            }
        }

        /* Final scaling: each element is multiplied by alpha exactly once. */
        if (alpha != 1.0) {
            for (i = 0; i < m; ++i) {
                double * restrict Bi = Bp + (unsigned long)i * ldb + (unsigned long)jb;
                for (j = 0; j < len; ++j)
                    Bi[j] *= alpha;
            }
        }
    }
}
