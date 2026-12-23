/* mm2: D = alpha * A * B * C + beta * D
 *
 * A: ni x nk (row-major, nk columns)
 * B: nk x nj (row-major, nj columns)
 * C: nj x nl (row-major, nl columns)
 * D: ni x nl (row-major, nl columns), input/output
 * tmp: ni x nj scratch space for the intermediate product alpha*A*B
 */
void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    long i, j, k;

    /* tmp = alpha * (A * B)
     * Loop order: initialize a row of tmp to zero, then accumulate
     * rank-1 updates walking A's rows and B's rows, which are both
     * accessed with unit stride.
     */
    for (i = 0; i < ni; i++) {
        const double *Arow = A + i * nk;
        double *tmpRow = tmp + i * nj;

        for (j = 0; j < nj; j++)
            tmpRow[j] = 0.0;

        for (k = 0; k < nk; k++) {
            const double a = alpha * Arow[k];
            const double *Brow = B + k * nj;

            if (a == 0.0)
                continue;

            for (j = 0; j < nj; j++)
                tmpRow[j] += a * Brow[j];
        }
    }

    /* D = beta * D + tmp * C
     * First scale the row of D by beta, then accumulate
     * rank-1 updates from tmp's rows and C's rows, both accessed
     * with unit stride.
     */
    for (i = 0; i < ni; i++) {
        const double *tmpRow = tmp + i * nj;
        double *Drow = D + i * nl;

        for (j = 0; j < nl; j++)
            Drow[j] *= beta;

        for (k = 0; k < nj; k++) {
            const double t = tmpRow[k];
            const double *Crow = C + k * nl;

            if (t == 0.0)
                continue;

            for (j = 0; j < nl; j++)
                Drow[j] += t * Crow[j];
        }
    }
}
