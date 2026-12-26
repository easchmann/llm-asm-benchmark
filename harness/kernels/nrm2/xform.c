/* Transformed-C control for nrm2: the sum of squares split into 16 partial sums (a reassociated reduction, as
   the LLM code does; within the 1e-8 tolerance), combined pairwise, then sqrt. No intrinsics. */
#include <math.h>

double ref_nrm2(long n, const double *restrict x)
{
    double s[16] = {0};
    long i = 0;
    for (; i + 16 <= n; i += 16)
        for (int u = 0; u < 16; u++)
            s[u] += x[i + u] * x[i + u];
    for (int w = 8; w > 0; w /= 2)
        for (int u = 0; u < w; u++)
            s[u] += s[u + w];
    double t = s[0];
    for (; i < n; i++)
        t += x[i] * x[i];
    return sqrt(t);
}
