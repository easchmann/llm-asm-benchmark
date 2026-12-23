void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
{
    long i;
    for (i = 0; i < nrows; i++) {
        double sum = 0.0;
        long start = rowptr[i];
        long end = rowptr[i + 1];
        long j;
        for (j = start; j < end; j++) {
            long c = col[j];
            sum += val[j] * x[c];
        }
        y[i] = sum;
    }
}
