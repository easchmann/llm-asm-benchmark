/* Matrix-vector accumulation kernels.
 *
 * x1[i] += sum_j A[i][j]   * y_1[j]   (row-wise traversal of A)
 * x2[i] += sum_j A[j][i]   * y_2[j]   (column access of A, blocked for cache)
 *
 * The blocked traversal for the x2 loop processes j in contiguous blocks;
 * within each block, each i still accumulates the j contributions in the
 * original increasing order, so the arithmetic order for every x2[i] is
 * exactly the same as in the reference loop.
 */

#define MVT_BLOCK 32

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1[i] += A[i,:] . y_1  : row-major traversal, fully sequential. */
    for (i = 0; i < n; i++) {
        const double *row = A + (long)i * n;
        double acc = x1[i];
        for (j = 0; j < n; j++) {
            acc += row[j] * y_1[j];
        }
        x1[i] = acc;
    }

    /* x2[i] += A[:,i] . y_2 : the reference is a column traversal
     * (A[j*n + i] strides by n).  Blocking over j folds the traversal so
     * that A is swept row-by-row in contiguous memory while each x2[i]
     * still receives its j-terms in the original order. */
    for (long jb = 0; jb < n; jb += MVT_BLOCK) {
        long je = jb + MVT_BLOCK;
        if (je > n)
            je = n;
        for (i = 0; i < n; i++) {
            double acc = x2[i];
            const double *arow = A + (long)jb * n + i;
            for (j = jb; j < je; j++) {
                acc += arow[(j - jb) * n] * y_2[j];
            }
            x2[i] = acc;
        }
    }
}
