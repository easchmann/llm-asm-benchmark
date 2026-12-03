/* Transformed-C control for syrk (contrast): in ref.c the innermost j loop reads A[j][k], a column (stride m).
   Here C[i][j] is computed as a dot product of the contiguous rows i and j of A, with 8 partial sums (a reassociated
   reduction, as the LLM code does; within the 1e-8 tolerance). No intrinsics. */
void ref_syrk(long n, long m, double alpha, double beta, double *restrict C, const double *restrict A)
{
    for (long i = 0; i < n; i++) {
        const double *ai = A + i * m;
        for (long j = 0; j <= i; j++) {
            const double *aj = A + j * m;
            double s[8] = {0, 0, 0, 0, 0, 0, 0, 0};
            long k = 0;
            for (; k + 8 <= m; k += 8)
                for (int u = 0; u < 8; u++)
                    s[u] += ai[k + u] * aj[k + u];
            double t = ((s[0] + s[4]) + (s[1] + s[5])) + ((s[2] + s[6]) + (s[3] + s[7]));
            for (; k < m; k++)
                t += ai[k] * aj[k];
            C[i * n + j] = beta * C[i * n + j] + alpha * t;
        }
    }
}
