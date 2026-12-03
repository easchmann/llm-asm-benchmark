/* Transformed-C control for bicg: ref.c already makes one pass over A; the column update s += r[i]*A[i][:]
   vectorises, but the row dot product q[i] = A[i][:].p is a serial reduction. Here it uses 8 partial sums
   (reassociated, within the 1e-8 tolerance), in the same single pass. No intrinsics. */
void ref_bicg(long m, long n, const double *restrict A, double *restrict s, double *restrict q,
              const double *restrict p, const double *restrict r)
{
    for (long j = 0; j < m; j++)
        s[j] = 0.0;
    for (long i = 0; i < n; i++) {
        const double *a = A + i * m;
        double ri = r[i];
        double acc[8] = {0, 0, 0, 0, 0, 0, 0, 0};
        long j = 0;
        for (; j + 8 <= m; j += 8)
            for (int u = 0; u < 8; u++) {
                s[j + u] += ri * a[j + u];
                acc[u] += a[j + u] * p[j + u];
            }
        double t = ((acc[0] + acc[4]) + (acc[1] + acc[5])) + ((acc[2] + acc[6]) + (acc[3] + acc[7]));
        for (; j < m; j++) {
            s[j] += ri * a[j];
            t += a[j] * p[j];
        }
        q[i] = t;
    }
}
