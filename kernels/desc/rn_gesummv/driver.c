#include "check.h"

void combo_matvec(double *out, const double *Q, double b2, long n, double *work, const double *P, double a1, const double *xv);
void ref_combo_matvec(double *out, const double *Q, double b2, long n, double *work, const double *P, double a1, const double *xv);

static const long SIZES[] = {1, 7, 13, 90};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long n = SIZES[q];
        double a1 = 1.5 + q, b2 = -0.75 + 0.5 * q;
        unsigned seed = 19300 + q;
        char label[48];
        snprintf(label, sizeof label, "%ld", n);
        begin(label);

        double *P = vec(n * n), *Q = vec(n * n), *work = vec(n), *xv = vec(n), *out = vec(n);
        fill(P, n * n, &seed);
        fill(Q, n * n, &seed);
        fill(work, n, &seed);
        fill(xv, n, &seed);
        fill(out, n, &seed);
        double *P0 = copy(P, n * n), *Q0 = copy(Q, n * n), *xv0 = copy(xv, n);
        double *work_ref = copy(work, n), *out_ref = copy(out, n);

        ref_combo_matvec(out_ref, Q0, b2, n, work_ref, P0, a1, xv0);
        ABI_CALL(combo_matvec, out, Q, b2, n, work, P, a1, xv);
        expect_abi();

        expect_close("out", out, out_ref, n);
        expect_unchanged("P", P, P0, n * n);
        expect_unchanged("Q", Q, Q0, n * n);
        expect_unchanged("xv", xv, xv0, n);
        expect_guards("P", P, n * n);
        expect_guards("Q", Q, n * n);
        expect_guards("work", work, n);
        expect_guards("xv", xv, n);
        expect_guards("out", out, n);
        end();

        vec_free(P); vec_free(Q); vec_free(work); vec_free(xv); vec_free(out);
        vec_free(P0); vec_free(Q0); vec_free(xv0); vec_free(work_ref); vec_free(out_ref);
    }
    return failed_sizes;
}
