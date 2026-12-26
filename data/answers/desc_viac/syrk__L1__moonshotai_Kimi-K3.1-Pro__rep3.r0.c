void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *a_i = A + i * m;
        double *c_i = C + i * n;

        for (long j = 0; j <= i; ++j) {
            const double *a_j = A + j * m;
            double sum = 0.0;

            for (long k = 0; k < m; ++k) {
                sum += a_i[k] * a_j[k];
            }

            c_i[j] = beta * c_i[j] + alpha * sum;
        }
    }
}
