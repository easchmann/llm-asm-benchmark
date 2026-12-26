#include "hydro.h"

void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres,
                double *qm, double *qp);
void ref_spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres,
                    double *qm, double *qp);

#define G 2

/* flat: 0 all ones, 1 random with exact zeros and ones, 2 random; floors: active above the smallest values */
#ifdef HELDOUT
static const struct {
    long n;
    int scenario, flat, floors;
} CASES[] = {{4, TUBE, 0, 0}, {6, STRONG, 1, 1}, {7, SOD, 1, 0}, {9, SMOOTH, 2, 0}, {13, STRONG, 1, 0}, {31, CONTACT, 2, 0}, {32, TUBE, 2, 1}, {63, VORTEX, 0, 0}, {65, NEARFLOOR, 1, 1}, {127, SUPERSONIC, 1, 0}, {129, STRONG, 2, 1}, {255, TUBE, 0, 0}, {256, STRONG, 1, 1}, {257, SOD, 1, 0}, {511, SMOOTH, 2, 0}, {513, STRONG, 1, 0}, {1023, CONTACT, 2, 0}, {1025, TUBE, 2, 1}, {2049, VORTEX, 0, 0}, {4099, NEARFLOOR, 1, 1}};
#else
static const struct {
    long n;
    int scenario, flat, floors;
} CASES[] = {{1, TUBE, 0, 0}, {2, STRONG, 1, 1}, {3, SOD, 1, 0}, {5, SMOOTH, 2, 0}, {33, STRONG, 1, 0},
             {40, CONTACT, 2, 0}, {64, TUBE, 2, 1}, {100, VORTEX, 0, 0}, {60, NEARFLOOR, 1, 1},
             {200, SUPERSONIC, 1, 0}, {1000, STRONG, 2, 1}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, m = n + 2 * G;
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s%s", n, SCENARIO[CASES[s].scenario], CASES[s].floors ? "_floors" : "");
        begin(label);

        double *q = vec(7 * m), *flat = vec(n), *want = vec(14 * n), *again = vec(14 * n);
        double smalldens = 1e-12, smallpres = 1e-12;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7300 + 100 * s + regen + SEED_SALT;
            hydro_state(q, m, CASES[s].scenario, &seed);
            for (long i = 0; i < n; i++)
                flat[i] = CASES[s].flat == 0 ? 1.0 : CASES[s].flat == 1 && i % 4 == 0 ? (double)(i / 4 % 2)
                        : unif(&seed, 0, 1);
            if (CASES[s].floors) {
                smalldens = 1.02 * hydro_min(q, m, DENS);
                smallpres = 1.02 * hydro_min(q, m, PRES);
            }
            ref_spark_weno(n, q, flat, smalldens, smallpres, want, want + 7 * n);
            double *qx = perturbed(q, 7 * m, &seed), *fx = perturbed(flat, n, &seed);
            ref_spark_weno(n, qx, fx, smalldens, smallpres, again, again + 7 * n);
            ok = stable(again, want, 14 * n);
            vec_free(qx); vec_free(fx);
        }
        report_regen(label, regen, ok);

        double *q0 = copy(q, 7 * m), *flat0 = copy(flat, n), *qm = vec(7 * n), *qp = vec(7 * n);
        ABI_CALL(spark_weno, n, q, flat, smalldens, smallpres, qm, qp);
        expect_abi();

        expect_close_2d("qm", qm, want, n, 7);
        expect_close_2d("qp", qp, want + 7 * n, n, 7);
        expect_unchanged("q", q, q0, 7 * m);
        expect_unchanged("flat", flat, flat0, n);
        expect_guards("q", q, 7 * m);
        expect_guards("flat", flat, n);
        expect_guards("qm", qm, 7 * n);
        expect_guards("qp", qp, 7 * n);
        end();

        vec_free(q); vec_free(q0); vec_free(flat); vec_free(flat0); vec_free(qm); vec_free(qp);
        vec_free(want); vec_free(again);
    }
    return failed_sizes;
}
