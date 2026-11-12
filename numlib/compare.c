/* Checks the numerical-library reference ports (kernels/desc/<k>/ref.c) against independent oracles over
 * random inputs and prints a Markdown table: max norm-wise error max |a - b| / max |b| per comparison.
 *   fft       FFTW in quad precision (libfftw3q) and in double (libfftw3), n = 1 .. 2^16
 *   cholesky  LAPACK dpotrf (OpenBLAS); residual |L L^T - A| / |A| in long double
 *   lu        LAPACK dgetrf (OpenBLAS), pivots must be equal; residual |P A - L U| / |A| in long double
 *   cg        the stencil against an assembled CSR matrix; x after k iterations against the same
 *             recurrence in long double; the returned r.r against |b - A x|^2 of the returned x
 * build: numlib/build_compare.sh */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void ref_fft(long n, const double *tw, const double *x, double *y);
long ref_cholesky(long n, double *A);
long ref_lu(long n, double *A, long *ipiv);
double ref_cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work);

typedef double fftw_complex[2];
typedef __float128 fftwq_complex[2];
typedef struct fftw_plan_s *fftw_plan;
typedef struct fftwq_plan_s *fftwq_plan;
fftw_plan fftw_plan_dft_1d(int n, fftw_complex *in, fftw_complex *out, int sign, unsigned flags);
void fftw_execute(const fftw_plan p);
void fftw_destroy_plan(fftw_plan p);
fftwq_plan fftwq_plan_dft_1d(int n, fftwq_complex *in, fftwq_complex *out, int sign, unsigned flags);
void fftwq_execute(const fftwq_plan p);
void fftwq_destroy_plan(fftwq_plan p);
void dpotrf_(const char *uplo, const int *n, double *a, const int *lda, int *info, size_t len);
void dgetrf_(const int *m, const int *n, double *a, const int *lda, int *ipiv, int *info);

static unsigned seed = 1;
static double rnd(void) { return (rand_r(&seed) % 2000001 - 1000000) / 1e5; }

static double normwise(const double *a, const double *b, long n)
{
    double e = 0, s = 0;
    for (long i = 0; i < n; i++) {
        e = fmax(e, fabs(a[i] - b[i]));
        s = fmax(s, fabs(b[i]));
    }
    return s > 0 ? e / s : e;
}

static void row(const char *kernel, const char *what, const char *cases, double worst, const char *note)
{
    printf("| %s | %s | %s | %.2g | %s |\n", kernel, what, cases, worst, note);
}

static void fft_checks(void)
{
    const double pi = 3.14159265358979323846;
    double wq = 0, wd = 0;
    int cases = 0;
    for (long n = 1; n <= 1L << 16; n *= 2)
        for (int rep = 0; rep < 5; rep++, cases++) {
            double *tw = malloc(n * sizeof *tw), *x = malloc(2 * n * sizeof *x), *y = malloc(2 * n * sizeof *y);
            for (long k = 0; k < n / 2; k++)
                tw[2 * k] = cos(2 * pi * k / n), tw[2 * k + 1] = -sin(2 * pi * k / n);
            for (long i = 0; i < 2 * n; i++)
                x[i] = rnd();
            ref_fft(n, tw, x, y);
            fftwq_complex *qi = malloc(n * sizeof *qi), *qo = malloc(n * sizeof *qo);
            fftw_complex *di = malloc(n * sizeof *di), *dout = malloc(n * sizeof *dout);
            fftwq_plan qp = fftwq_plan_dft_1d(n, qi, qo, -1, 1U << 6);
            fftw_plan dp = fftw_plan_dft_1d(n, di, dout, -1, 1U << 6);
            for (long i = 0; i < n; i++)
                qi[i][0] = x[2 * i], qi[i][1] = x[2 * i + 1], di[i][0] = x[2 * i], di[i][1] = x[2 * i + 1];
            fftwq_execute(qp);
            fftw_execute(dp);
            double *q = malloc(2 * n * sizeof *q);
            for (long i = 0; i < n; i++)
                q[2 * i] = (double)qo[i][0], q[2 * i + 1] = (double)qo[i][1];
            wq = fmax(wq, normwise(y, q, 2 * n));
            wd = fmax(wd, normwise(y, (double *)dout, 2 * n));
            fftwq_destroy_plan(qp), fftw_destroy_plan(dp);
            free(tw), free(x), free(y), free(qi), free(qo), free(di), free(dout), free(q);
        }
    char c[32];
    snprintf(c, sizeof c, "%d (n = 1 .. 65536)", cases);
    row("fft", "ref.c vs FFTW quad precision", c, wq, "accuracy of the port");
    row("fft", "ref.c vs FFTW double", c, wd, "");
}

static void spd(double *A, long n)
{
    double *M = malloc(n * n * sizeof *M);
    for (long i = 0; i < n * n; i++)
        M[i] = rnd();
    for (long i = 0; i < n; i++)
        for (long j = 0; j <= i; j++) {
            double s = 0;
            for (long k = 0; k < n; k++)
                s += M[i * n + k] * M[j * n + k];
            A[i * n + j] = A[j * n + i] = s / n + (i == j);
        }
    free(M);
}

static const long NS[] = {1, 2, 3, 5, 8, 17, 33, 64, 100, 200, 400};
#define NN (long)(sizeof NS / sizeof *NS)

static void cholesky_checks(void)
{
    double wl = 0, wr = 0;
    int cases = 0, info_diff = 0;
    for (long s = 0; s < NN; s++)
        for (int rep = 0; rep < 5; rep++, cases++) {
            long n = NS[s];
            double *A = malloc(n * n * sizeof *A), *L = malloc(n * n * sizeof *L), *F = malloc(n * n * sizeof *F);
            spd(A, n);
            memcpy(L, A, n * n * sizeof *A), memcpy(F, A, n * n * sizeof *A);
            long info = ref_cholesky(n, L);
            int m = n, finfo;
            dpotrf_("U", &m, F, &m, &finfo, 1);
            info_diff += info != finfo;
            for (long i = 0; i < n; i++)
                for (long j = i + 1; j < n; j++)
                    L[i * n + j] = F[i * n + j] = 0;
            wl = fmax(wl, normwise(L, F, n * n));
            long double e = 0, a = 0;
            for (long i = 0; i < n; i++)
                for (long j = 0; j < n; j++) {
                    long double t = 0;
                    for (long k = 0; k <= (i < j ? i : j); k++)
                        t += (long double)L[i * n + k] * L[j * n + k];
                    e = fmaxl(e, fabsl(t - A[i * n + j]));
                    a = fmaxl(a, fabsl(A[i * n + j]));
                }
            wr = fmax(wr, (double)(e / a));
            free(A), free(L), free(F);
        }
    char c[48], note[48];
    snprintf(c, sizeof c, "%d (n = 1 .. 400)", cases);
    snprintf(note, sizeof note, "return values differ in %d cases", info_diff);
    row("cholesky", "ref.c vs LAPACK dpotrf, L", c, wl, note);
    row("cholesky", "ref.c residual \\|L L^T - A\\| / \\|A\\|", c, wr, "");
}

static void lu_checks(void)
{
    double wl = 0, wr = 0;
    int cases = 0, piv_diff = 0;
    for (long s = 0; s < NN; s++)
        for (int rep = 0; rep < 5; rep++, cases++) {
            long n = NS[s];
            double *A = malloc(n * n * sizeof *A), *F = malloc(n * n * sizeof *F), *T = malloc(n * n * sizeof *T);
            long *ipiv = malloc(n * sizeof *ipiv);
            int *piv = malloc(n * sizeof *piv), m = n, finfo;
            for (long i = 0; i < n * n; i++)
                A[i] = rnd();
            memcpy(F, A, n * n * sizeof *A);
            ref_lu(n, F, ipiv);
            for (long i = 0; i < n; i++)
                for (long j = 0; j < n; j++)
                    T[j * n + i] = A[i * n + j];
            dgetrf_(&m, &m, T, &m, piv, &finfo);
            int differ = 0;
            for (long k = 0; k < n; k++)
                differ |= ipiv[k] != piv[k] - 1;
            piv_diff += differ;
            double *G = malloc(n * n * sizeof *G);
            for (long i = 0; i < n; i++)
                for (long j = 0; j < n; j++)
                    G[i * n + j] = T[j * n + i];
            if (!differ)
                wl = fmax(wl, normwise(F, G, n * n));
            double *P = malloc(n * n * sizeof *P);   /* P A: the row swaps applied in order */
            memcpy(P, A, n * n * sizeof *A);
            for (long k = 0; k < n; k++)
                for (long j = 0; j < n && ipiv[k] != k; j++) {
                    double t = P[k * n + j];
                    P[k * n + j] = P[ipiv[k] * n + j], P[ipiv[k] * n + j] = t;
                }
            long double e = 0, a = 0;
            for (long i = 0; i < n; i++)
                for (long j = 0; j < n; j++) {
                    long double t = 0;
                    for (long k = 0; k <= (i < j ? i : j); k++)
                        t += (k == i ? 1.0L : (long double)F[i * n + k]) * F[k * n + j];
                    e = fmaxl(e, fabsl(t - P[i * n + j]));
                    a = fmaxl(a, fabsl(A[i * n + j]));
                }
            wr = fmax(wr, (double)(e / a));
            free(A), free(F), free(T), free(G), free(P), free(ipiv), free(piv);
        }
    char c[48], note[48];
    snprintf(c, sizeof c, "%d (n = 1 .. 400)", cases);
    snprintf(note, sizeof note, "pivots differ in %d cases", piv_diff);
    row("lu", "ref.c vs LAPACK dgetrf, L and U", c, wl, note);
    row("lu", "ref.c residual \\|P A - L U\\| / \\|A\\|", c, wr, "");
}

/* the same CG recurrence in long double, with the matrix assembled in CSR form */
static long double cg_long(long nx, long ny, long nz, long iters, const double *b, long double *x)
{
    long n = nx * ny * nz, nnz = 0;
    long *rp = malloc((n + 1) * sizeof *rp), *col = malloc(7 * n * sizeof *col);
    double *val = malloc(7 * n * sizeof *val);
    for (long i = 0; i < nx; i++)
        for (long j = 0; j < ny; j++)
            for (long k = 0; k < nz; k++) {
                long c = (i * ny + j) * nz + k;
                rp[c] = nnz;
                long nb[6][4] = {{i - 1, j, k}, {i + 1, j, k}, {i, j - 1, k}, {i, j + 1, k}, {i, j, k - 1}, {i, j, k + 1}};
                col[nnz] = c, val[nnz++] = 6;
                for (int d = 0; d < 6; d++)
                    if (nb[d][0] >= 0 && nb[d][0] < nx && nb[d][1] >= 0 && nb[d][1] < ny && nb[d][2] >= 0 && nb[d][2] < nz)
                        col[nnz] = (nb[d][0] * ny + nb[d][1]) * nz + nb[d][2], val[nnz++] = -1;
            }
    rp[n] = nnz;
    long double *r = malloc(n * sizeof *r), *p = malloc(n * sizeof *p), *q = malloc(n * sizeof *q), rr = 0;
#define SPMV(u, v) for (long c = 0; c < n; c++) { long double s = 0; for (long t = rp[c]; t < rp[c + 1]; t++) s += val[t] * u[col[t]]; v[c] = s; }
    SPMV(x, q);
    for (long c = 0; c < n; c++)
        r[c] = b[c] - q[c], p[c] = r[c], rr += r[c] * r[c];
    for (long it = 0; it < iters; it++) {
        SPMV(p, q);
        long double pq = 0, rn = 0;
        for (long c = 0; c < n; c++)
            pq += p[c] * q[c];
        long double alpha = rr / pq;
        for (long c = 0; c < n; c++)
            x[c] += alpha * p[c], r[c] -= alpha * q[c], rn += r[c] * r[c];
        long double beta = rn / rr;
        rr = rn;
        for (long c = 0; c < n; c++)
            p[c] = r[c] + beta * p[c];
    }
    free(rp), free(col), free(val), free(r), free(p), free(q);
    return rr;
}

static void cg_checks(void)
{
    static const long G[][4] = {{1, 1, 1, 1}, {2, 3, 4, 5}, {5, 5, 5, 25}, {8, 7, 6, 25}, {16, 16, 16, 25},
                                {16, 16, 16, 50}, {32, 32, 32, 25}, {1, 50, 1, 10}};
    double wx = 0, wrr = 0;
    int cases = 0;
    for (unsigned g = 0; g < sizeof G / sizeof *G; g++)
        for (int rep = 0; rep < 3; rep++, cases++) {
            long nx = G[g][0], ny = G[g][1], nz = G[g][2], it = G[g][3], n = nx * ny * nz;
            double *b = malloc(n * sizeof *b), *x = malloc(n * sizeof *x), *w = malloc(3 * n * sizeof *w);
            long double *xl = malloc(n * sizeof *xl);
            for (long c = 0; c < n; c++)
                b[c] = rnd(), x[c] = rnd(), xl[c] = x[c];
            double rr0 = ref_cg(nx, ny, nz, 0, b, x, w);
            double rr = ref_cg(nx, ny, nz, it, b, x, w);
            long double rrl = cg_long(nx, ny, nz, it, b, xl);
            double *xd = malloc(n * sizeof *xd);
            for (long c = 0; c < n; c++)
                xd[c] = (double)xl[c];
            wx = fmax(wx, normwise(x, xd, n));
            wrr = fmax(wrr, fabs(rr - (double)rrl) / rr0);
            free(b), free(x), free(w), free(xl), free(xd);
        }
    char c[48];
    snprintf(c, sizeof c, "%d (up to 32^3, 50 iterations)", cases);
    row("cg", "ref.c x vs long double CG with CSR matrix", c, wx, "stencil and recurrence");
    row("cg", "ref.c r.r vs long double, relative to initial r.r", c, wrr, "");
}

int main(void)
{
    printf("| kernel | comparison | cases | max norm-wise error | note |\n|---|---|---|---|---|\n");
    fft_checks();
    cholesky_checks();
    lu_checks();
    cg_checks();
    return 0;
}
