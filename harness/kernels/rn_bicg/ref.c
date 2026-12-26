void ref_fwd_bwd_apply(const double *w, double *g, const double *M, long cols, double *h, const double *z, long rows)
{
    for (long i = 0; i < rows; i++)
        g[i] = 0.0;
    for (long j = 0; j < cols; j++) {
        h[j] = 0.0;
        for (long i = 0; i < rows; i++) {
            g[i] = g[i] + w[j] * M[j * rows + i];
            h[j] = h[j] + M[j * rows + i] * z[i];
        }
    }
}
