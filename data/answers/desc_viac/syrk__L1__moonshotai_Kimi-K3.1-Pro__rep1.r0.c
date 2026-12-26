void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        double * const c_row = C + i * n;
        const double * const a_i = A + i * m;

        for (long j = 0; j <= i; ++j) {
            const double * const a_j = A + j * m;
            double sum = 0.0;

            for (long k = 0; k < m; ++k) {
                sum += a_i[k] * a_j[k];
            }

            c_row[j] = beta * c_row[j] + alpha * sum;
        }
    }
}
