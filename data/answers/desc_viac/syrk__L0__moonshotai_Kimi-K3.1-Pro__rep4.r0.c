void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *ai = A + i * m;
        double *ci = C + i * n;
        long j = 0;

        /* Compute four independent dot products together. */
        for (; j + 3 <= i; j += 4) {
            const double *a0 = A + j * m;
            const double *a1 = a0 + m;
            const double *a2 = a1 + m;
            const double *a3 = a2 + m;

            double c0 = ci[j] * beta;
            double c1 = ci[j + 1] * beta;
            double c2 = ci[j + 2] * beta;
            double c3 = ci[j + 3] * beta;

            for (long k = 0; k < m; ++k) {
                const double a = alpha * ai[k];
                c0 += a * a0[k];
                c1 += a * a1[k];
                c2 += a * a2[k];
                c3 += a * a3[k];
            }

            ci[j] = c0;
            ci[j + 1] = c1;
            ci[j + 2] = c2;
            ci[j + 3] = c3;
        }

        for (; j <= i; ++j) {
            const double *aj = A + j * m;
            double cij = ci[j] * beta;

            for (long k = 0; k < m; ++k)
                cij += alpha * ai[k] * aj[k];

            ci[j] = cij;
        }
    }
}
