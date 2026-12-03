/* Transformed-C control for gemver: four sweeps over A reduced to two. Pass 1 updates row i of A and, from the
   updated row, adds beta*A[i][:]*y[i] to x (the transposed product by contiguous rows, same order of terms as
   ref.c). Then x += z. Pass 2 computes w += alpha * A[i][:].x with 8 partial sums (reassociated, within the 1e-8
   tolerance). No intrinsics. */
void ref_gemver(long n, double alpha, double beta, double *restrict A, const double *restrict u1,
                const double *restrict v1, const double *restrict u2, const double *restrict v2, double *restrict w,
                double *restrict x, const double *restrict y, const double *restrict z)
{
    for (long i = 0; i < n; i++) {
        double *a = A + i * n;
        double a1 = u1[i], a2 = u2[i], yi = y[i];
        for (long j = 0; j < n; j++) {
            double v = a[j] + a1 * v1[j] + a2 * v2[j];
            a[j] = v;
            x[j] = x[j] + beta * v * yi;
        }
    }
    for (long i = 0; i < n; i++)
        x[i] = x[i] + z[i];
    for (long i = 0; i < n; i++) {
        const double *a = A + i * n;
        double acc[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        long j = 0;
        for (; j + 8 <= n; j += 8)
            for (int u = 0; u < 8; u++)
                acc[u] += a[j + u] * x[j + u];
        double t = ((acc[0] + acc[4]) + (acc[1] + acc[5])) + ((acc[2] + acc[6]) + (acc[3] + acc[7]));
        for (; j < n; j++)
            t += a[j] * x[j];
        w[i] = w[i] + alpha * t;
    }
}
