#include "check.h"

void cross_accumulate(const double *b, double *v, long n, const double *K, double *u, const double *c);
void ref_cross_accumulate(const double *b, double *v, long n, const double *K, double *u, const double *c);

static const long SIZES[] = {1, 7, 13, 300};

int main(void)
{
    for (unsigned q = 0; q < sizeof SIZES / sizeof *SIZES; q++) {
        long n = SIZES[q];
        unsigned seed = 14000 + q;
        char label[48];
        snprintf(label, sizeof label, "%ld", n);
        begin(label);

        double *K = vec(n * n), *b = vec(n), *c = vec(n), *u = vec(n), *v = vec(n);
        fill(K, n * n, &seed);
        fill(b, n, &seed);
        fill(c, n, &seed);
        fill(u, n, &seed);
        fill(v, n, &seed);
        double *K0 = copy(K, n * n), *b0 = copy(b, n), *c0 = copy(c, n), *u_ref = copy(u, n), *v_ref = copy(v, n);

        ref_cross_accumulate(b0, v_ref, n, K0, u_ref, c0);
        ABI_CALL(cross_accumulate, b, v, n, K, u, c);
        expect_abi();

        expect_close("u", u, u_ref, n);
        expect_close("v", v, v_ref, n);
        expect_unchanged("K", K, K0, n * n);
        expect_unchanged("b", b, b0, n);
        expect_unchanged("c", c, c0, n);
        expect_guards("K", K, n * n);
        expect_guards("b", b, n);
        expect_guards("c", c, n);
        expect_guards("u", u, n);
        expect_guards("v", v, n);
        end();

        vec_free(K); vec_free(b); vec_free(c); vec_free(u); vec_free(v);
        vec_free(K0); vec_free(b0); vec_free(c0); vec_free(u_ref); vec_free(v_ref);
    }
    return failed_sizes;
}
