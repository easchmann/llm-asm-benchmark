/* Transformed-C control for atax: one pass over the rows of A as in ref.c, with the row dot product tmp[i] =
   A[i][:].x split into 8 partial sums (reassociated, within the 1e-8 tolerance); the update y += A[i][:]*tmp[i]
   is unchanged. No intrinsics. */
void ref_atax(long m, long n, const double *restrict A, const double *restrict x, double *restrict y,
              double *restrict tmp)
{
    for (long j = 0; j < n; j++)
        y[j] = 0.0;
    for (long i = 0; i < m; i++) {
        const double *a = A + i * n;
        double acc[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        long j = 0;
        for (; j + 8 <= n; j += 8)
            for (int u = 0; u < 8; u++)
                acc[u] += a[j + u] * x[j + u];
        double t = ((acc[0] + acc[4]) + (acc[1] + acc[5])) + ((acc[2] + acc[6]) + (acc[3] + acc[7]));
        for (; j < n; j++)
            t += a[j] * x[j];
        tmp[i] = t;
        for (long j = 0; j < n; j++)
            y[j] += a[j] * t;
    }
}
