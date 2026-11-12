/* iters steps of the unpreconditioned conjugate gradient method for A x = b, where A is the 3D
 * 7-point Laplacian on an nx x ny x nz grid with zero Dirichlet boundary, applied without storing
 * it: (A u)(i,j,k) = 6 u(i,j,k) minus its six neighbours, neighbours outside the grid counting as 0.
 * Grid point (i, j, k) is at index (i * ny + j) * nz + k.  x holds the start vector on entry and
 * the iterate on return; work holds 3 nx ny nz doubles of scratch (r, p and q = A p).  Returns
 * r.r of the final residual.  The recurrences are those of HPCG's unpreconditioned CG. */
static void apply(long nx, long ny, long nz, const double *u, double *v)
{
    for (long i = 0; i < nx; i++)
        for (long j = 0; j < ny; j++)
            for (long k = 0; k < nz; k++) {
                long c = (i * ny + j) * nz + k;
                double s = 6.0 * u[c];
                if (i > 0)
                    s -= u[c - ny * nz];
                if (i < nx - 1)
                    s -= u[c + ny * nz];
                if (j > 0)
                    s -= u[c - nz];
                if (j < ny - 1)
                    s -= u[c + nz];
                if (k > 0)
                    s -= u[c - 1];
                if (k < nz - 1)
                    s -= u[c + 1];
                v[c] = s;
            }
}

static double dot(long n, const double *a, const double *b)
{
    double s = 0.0;
    for (long i = 0; i < n; i++)
        s += a[i] * b[i];
    return s;
}

double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
{
    long n = nx * ny * nz;
    double *r = work, *p = work + n, *q = work + 2 * n;
    apply(nx, ny, nz, x, q);
    for (long i = 0; i < n; i++) {
        r[i] = b[i] - q[i];
        p[i] = r[i];
    }
    double rr = dot(n, r, r);
    for (long it = 0; it < iters; it++) {
        apply(nx, ny, nz, p, q);
        double alpha = rr / dot(n, p, q);
        for (long i = 0; i < n; i++) {
            x[i] += alpha * p[i];
            r[i] -= alpha * q[i];
        }
        double rr_new = dot(n, r, r);
        double beta = rr_new / rr;
        rr = rr_new;
        for (long i = 0; i < n; i++)
            p[i] = r[i] + beta * p[i];
    }
    return rr;
}
