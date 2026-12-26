void spmv(long nrows, long ncols, const long *rowptr, const long *col,
          const double *val, const double *x, double *y)
{
    (void)ncols;

    for (long i = 0; i < nrows; ++i) {
        const long begin = rowptr[i];
        const long end = rowptr[i + 1];
        double sum = 0.0;

        for (long j = begin; j < end; ++j) {
            sum += val[j] * x[col[j]];
        }

        y[i] = sum;
    }
}
