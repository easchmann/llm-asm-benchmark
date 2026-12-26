   /* mvt: variant of the PolyBench "MVT" kernel.
    *
    *   x1[i] += sum_j A[i][j] * y_1[j]      (row-wise dot products)
    *   x2[i] += sum_j A[j][i] * y_2[j]      (column-wise dot products)
    *
    * A is stored row-major as an n x n matrix, so element (i, j) lives at
    * A[i*n + j].  Both passes traverse A row by row (i.e. linearly in memory),
    * which keeps the accesses cache friendly; the column-wise sum is done by
    * fixing a row and sweeping over the columns, so contributions to x2[] are
    * still produced in increasing row order, exactly as in the definition
    * above.  The accumulation order of every sum is therefore identical to the
    * order given by the two nested loops in the specification (so results are
    * bit-identical to the naive formulation, up to compiler FMA contraction).
    *
    * The arrays are guaranteed not to overlap, so the accumulators are kept in
    * registers while a row is processed and written back once.
    */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double acc = x1[i];

        for (j = 0; j < n; ++j) {
            acc += row[j] * y_1[j];
        }

        x1[i] = acc;
    }

    for (j = 0; j < n; ++j) {
        const double *row = A + j * n;
        const double y2j = y_2[j];

        for (i = 0; i < n; ++i) {
            x2[i] += row[i] * y2j;
        }
    }
}
