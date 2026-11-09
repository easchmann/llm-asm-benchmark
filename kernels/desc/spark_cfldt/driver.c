#include <float.h>

#include "hydro.h"

double spark_cfldt(long n, const double *q, double dx, double cfl);
double ref_spark_cfldt(long n, const double *q, double dx, double cfl);

/* still: every cell at rest with zero pressure, so the largest rate is 0 */
static const struct {
    long n;
    int scenario, still;
} CASES[] = {{1, TUBE, 0}, {2, SMOOTH, 0}, {3, TUBE, 1}, {3, SOD, 0}, {7, SUPERSONIC, 0}, {33, CONTACT, 0},
             {50, VORTEX, 0}, {60, NEARFLOOR, 0}, {100, STRONG, 0}, {1000, SMOOTH, 0}};

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n;
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s%s", n, SCENARIO[CASES[s].scenario], CASES[s].still ? "_still" : "");
        begin(label);

        double *q = vec(7 * n), dx = 1, cfl = 1, want = 0, again;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7600 + 100 * s + regen;
            hydro_state(q, n, CASES[s].scenario, &seed);
            if (CASES[s].still)
                for (long i = 0; i < n; i++)
                    q[7 * i + VELX] = q[7 * i + PRES] = 0;
            dx = logunif(&seed, 1e-3, 1);
            cfl = unif(&seed, 0.1, 0.9);
            want = ref_spark_cfldt(n, q, dx, cfl);
            double *qx = perturbed(q, 7 * n, &seed);
            again = ref_spark_cfldt(n, qx, dx, cfl);
            ok = stable(&again, &want, 1);
            vec_free(qx);
        }
        report_regen(label, regen, ok);

        double *q0 = copy(q, 7 * n);
        double got = ABI_CALL(spark_cfldt, n, q, dx, cfl);
        expect_abi();

        expect_close("return value", &got, &want, 1);
        expect_unchanged("q", q, q0, 7 * n);
        expect_guards("q", q, 7 * n);
        end();

        vec_free(q); vec_free(q0);
    }
    return failed_sizes;
}
