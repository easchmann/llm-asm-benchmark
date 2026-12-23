void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    /* The caller guarantees that none of the arrays overlap. */
    const double *restrict Ar = A;
    const double *restrict Br = B;
    const double *restrict xr = x;
    double *restrict tr = tmp;
    double *restrict yr = y;

    for (long i = 0; i < n; i++) {
        const double *restrict arow = Ar + i * n;
        const double *restrict brow = Br + i * n;
        double suma = 0.0;
        double sumb = 0.0;

        for (long j = 0; j < n; j++) {
            suma += arow[j] * xr[j];
            sumb += brow[j] * xr[j];
        }

        tr[i] = suma;
        yr[i] = alpha * suma + beta * sumb;
    }
}
