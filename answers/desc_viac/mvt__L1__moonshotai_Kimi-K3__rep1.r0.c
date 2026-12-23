void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    enum { ROW_BLOCK = 64, COLUMN_BLOCK = 256 };

    double *restrict x1_out = x1;
    double *restrict x2_out = x2;
    const double *restrict y1_in = y_1;
    const double *restrict y2_in = y_2;
    const double *restrict a = A;

    for (long ib = 0; ib < n; ib += ROW_BLOCK) {
        long row_count = n - ib;
        if (row_count > ROW_BLOCK) {
            row_count = ROW_BLOCK;
        }

        double x1_partial[ROW_BLOCK] = { 0.0 };

        for (long jb = 0; jb < n; jb += COLUMN_BLOCK) {
            const long column_end =
                (jb + COLUMN_BLOCK < n) ? jb + COLUMN_BLOCK : n;

            for (long r = 0; r < row_count; ++r) {
                const long i = ib + r;
                const double *restrict row = a + i * n;
                const double y2_i = y2_in[i];
                double sum = x1_partial[r];

                for (long j = jb; j < column_end; ++j) {
                    sum += row[j] * y1_in[j];
                }
                x1_partial[r] = sum;

                for (long j = jb; j < column_end; ++j) {
                    x2_out[j] += row[j] * y2_i;
                }
            }
        }

        for (long r = 0; r < row_count; ++r) {
            x1_out[ib + r] += x1_partial[r];
        }
    }
}
