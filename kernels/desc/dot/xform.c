/* Transformed-C control for dot: the sum split into 16 partial sums (a reassociated reduction, as the LLM code
   does; within the 1e-8 tolerance), combined pairwise at the end. No intrinsics. */
double ref_dot(long n, const double *restrict x, const double *restrict y)
{
    double s[16] = {0};
    long i = 0;
    for (; i + 16 <= n; i += 16)
        for (int u = 0; u < 16; u++)
            s[u] += x[i + u] * y[i + u];
    for (int w = 8; w > 0; w /= 2)
        for (int u = 0; u < w; u++)
            s[u] += s[u + w];
    double t = s[0];
    for (; i < n; i++)
        t += x[i] * y[i];
    return t;
}
