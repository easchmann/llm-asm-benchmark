void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *arow = A + i * n;
        const double *brow = B + i * n;
        double suma = 0.0;
        double sumb = 0.0;

        for (long j = 0; j < n; j++) {
            double xj = x[j];
            suma += arow[j] * xj;
            sumb += brow[j] * xj;
        }

        tmp[i] = suma;
        y[i] = alpha * suma + beta * sumb;
    }
}
