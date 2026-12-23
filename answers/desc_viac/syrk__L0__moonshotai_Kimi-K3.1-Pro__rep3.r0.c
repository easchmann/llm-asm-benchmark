void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        double *const ci = C + i * n;
        const double *const ai = A + i * m;
        long j = 0;

        /* Compute four independent dot products at a time. */
        for (; j + 3 <= i; j += 4) {
            const double *const a0 = A + j * m;
            const double *const a1 = a0 + m;
            const double *const a2 = a1 + m;
            const double *const a3 = a2 + m;

            double s0 = ci[j] * beta;
            double s1 = ci[j + 1] * beta;
            double s2 = ci[j + 2] * beta;
            double s3 = ci[j + 3] * beta;

            for (long k = 0; k < m; ++k) {
                const double t = alpha * ai[k];
                s0 += t * a0[k];
                s1 += t * a1[k];
                s2 += t * a2[k];
                s3 += t * a3[k];
            }

            ci[j] = s0;
            ci[j + 1] = s1;
            ci[j + 2] = s2;
            ci[j + 3] = s3;
        }

        for (; j <= i; ++j) {
            const double *const aj = A + j * m;
            double sum = ci[j] * beta;

            for (long k = 0; k < m; ++k)
                sum += (alpha * ai[k]) * aj[k];

            ci[j] = sum;
        }
    }
}
