#include "numlib.h"

double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work);
double ref_cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work);

#ifdef HELDOUT
static const long CASES[][4] = {{2, 2, 2, 3}, {3, 5, 7, 13}, {7, 3, 5, 1}, {17, 1, 1, 9}, {1, 1, 31, 40}, {9, 8, 7, 30}, {32, 32, 32, 40}, {20, 24, 28, 50}};
#else
static const long CASES[][4] = {{1, 1, 1, 1}, {3, 1, 9, 0}, {2, 3, 4, 5}, {1, 20, 1, 10}, {5, 5, 5, 25},
                                {8, 7, 6, 25}, {16, 16, 16, 25}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long nx = CASES[s][0], ny = CASES[s][1], nz = CASES[s][2], iters = CASES[s][3], n = nx * ny * nz;
        unsigned seed = 9400 + s + SEED_SALT;
        char label[64];
        snprintf(label, sizeof label, "%ldx%ldx%ld_iters%ld", nx, ny, nz, iters);
        begin(label);

        double *b = vec(n), *x = vec(n), *work = vec(3 * n);
        fill(b, n, &seed);
        fill(x, n, &seed);
        fill(work, 3 * n, &seed);
        double *b0 = copy(b, n), *x_ref = copy(x, n), *work_ref = copy(work, 3 * n);

        double want = ref_cg(nx, ny, nz, iters, b0, x_ref, work_ref);
        /* r.r of the start vector: the return value is compared relative to it, since r.r of a
           converged iterate has no correct digits */
        double *x1 = copy(x, n), *work1 = copy(work, 3 * n);
        double r0 = ref_cg(nx, ny, nz, 0, b0, x1, work1);
        vec_free(x1); vec_free(work1);
        double got = ABI_CALL(cg, nx, ny, nz, iters, b, x, work);
        expect_abi();

        if (!(fabs(got - want) <= RTOL * r0 + ATOL))
            fail("return value %.17g, expected %.17g (tolerance %g times the initial r.r %g)", got, want, RTOL, r0);
        expect_normwise("x", x, x_ref, n);
        expect_unchanged("b", b, b0, n);
        expect_guards("b", b, n);
        expect_guards("x", x, n);
        expect_guards("work", work, 3 * n);
        end();

        vec_free(b); vec_free(x); vec_free(work);
        vec_free(b0); vec_free(x_ref); vec_free(work_ref);
    }
    return failed_sizes;
}
