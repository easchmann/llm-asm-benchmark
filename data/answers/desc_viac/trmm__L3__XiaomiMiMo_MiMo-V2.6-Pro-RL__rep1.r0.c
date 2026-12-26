/* trmm:  B := alpha * A^T * B
 *
 * A is an m x m unit lower triangular matrix, stored row-major; only the
 * entries A(k,i) with k > i are meaningful (the diagonal is implicitly 1),
 * the remaining entries are ignored.
 * B is an m x n matrix, stored row-major, and is overwritten in place with
 * the result.  A and B do not overlap.
 *
 * Row i of A^T is column i of A, so
 *
 *      C(i,:) = B(i,:) + sum_{k>i} A(k,i) * B(k,:),      B := alpha * C
 *
 * Rows are processed from top to bottom; when row i is finished, the rows
 * k > i that it needs are still untouched (they are written only later),
 * which allows the whole computation to happen in place.
 *
 * Computation is done in column tiles so that the touched part of B stays in
 * cache; the order in which every individual entry is accumulated (k = i+1,
 * ..., m-1, followed by the scaling by alpha) is identical to the plain
 * formula above.
 */

void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const long NB = 64;          /* number of columns processed at a time */
    long jb, jend, i, j, k;

    if (m <= 0 || n <= 0)
        return;

    for (jb = 0; jb < n; jb += NB) {
        jend = jb + NB;
        if (jend > n)
            jend = n;

        for (i = 0; i < m; ++i) {
            double *Bi = B + i * n;

            /* unit diagonal supplies B(i,:) itself; A(k,i), k > i supplies
               the rest, all read from rows that are still unmodified */
            for (k = i + 1; k < m; ++k) {
                double a = A[k * m + i];
                const double *Bk = B + k * n;

                j = jb;
                for (; j + 3 < jend; j += 4) {
                    double b0 = Bk[j],     b1 = Bk[j + 1];
                    double b2 = Bk[j + 2], b3 = Bk[j + 3];
                    Bi[j]     += a * b0;
                    Bi[j + 1] += a * b1;
                    Bi[j + 2] += a * b2;
                    Bi[j + 3] += a * b3;
                }
                for (; j < jend; ++j)
                    Bi[j] += a * Bk[j];
            }

            /* scale the finished row by alpha */
            if (alpha != 1.0) {
                for (j = jb; j < jend; ++j)
                    Bi[j] *= alpha;
            }
        }
    }
}
