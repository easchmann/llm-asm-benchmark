void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *arow = A + i * n;
        const double *brow = B + i * n;

        double sa0 = 0.0, sa1 = 0.0, sa2 = 0.0, sa3 = 0.0;
        double sb0 = 0.0, sb1 = 0.0, sb2 = 0.0, sb3 = 0.0;

        long j = 0;
        for (; j + 4 <= n; j += 4) {
            sa0 += arow[j    ] * x[j    ];
            sb0 += brow[j    ] * x[j    ];
            sa1 += arow[j + 1] * x[j + 1];
            sb1 += brow[j + 1] * x[j + 1];
            sa2 += arow[j + 2] * x[j + 2];
            sb2 += brow[j + 2] * x[j + 2];
            sa3 += arow[j + 3] * x[j + 3];
            sb3 += brow[j + 3] * x[j + 3];
        }
        for (; j < n; ++j) {
            sa0 += arow[j] * x[j];
            sb0 += brow[j] * x[j];
        }

        double sa = (sa0 + sa1) + (sa2 + sa3);
        double sb = (sb0 + sb1) + (sb2 + sb3);

        tmp[i] = sa;
        y[i] = alpha * sa + beta * sb;
    }
}
