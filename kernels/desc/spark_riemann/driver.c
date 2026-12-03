#include "hydro.h"

void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid,
                   double tiny, double *flux);
void ref_spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid,
                       double tiny, double *flux);

/* tiny: 1 above the smallest face density, 2 above the smallest face pressure, so some faces have zero flux */
#ifdef HELDOUT
static const struct {
    long n;
    int scenario, hybrid, tiny;
} CASES[] = {{4, TUBE, 0, 0}, {6, STRONG, 1, 0}, {7, SOD, 0, 0}, {9, SUPERSONIC, 0, 0}, {13, STRONG, 1, 1}, {31, CONTACT, 1, 0}, {32, STRONG, 0, 2}, {63, VORTEX, 0, 0}, {65, NEARFLOOR, 1, 1}, {127, SUPERSONIC, 1, 0}, {129, TUBE, 1, 0}, {255, TUBE, 0, 0}, {256, STRONG, 1, 0}, {257, SOD, 0, 0}, {511, SUPERSONIC, 0, 0}, {513, STRONG, 1, 1}, {1023, CONTACT, 1, 0}, {1025, STRONG, 0, 2}, {2049, VORTEX, 0, 0}, {4099, NEARFLOOR, 1, 1}};
#else
static const struct {
    long n;
    int scenario, hybrid, tiny;
} CASES[] = {{1, TUBE, 0, 0}, {2, STRONG, 1, 0}, {3, SOD, 0, 0}, {5, SUPERSONIC, 0, 0}, {17, STRONG, 1, 1},
             {40, CONTACT, 1, 0}, {64, STRONG, 0, 2}, {100, VORTEX, 0, 0}, {60, NEARFLOOR, 1, 1},
             {200, SUPERSONIC, 1, 0}, {1000, TUBE, 1, 0}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, m = n + 2, nf = 5 * (n + 1);
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s%s%s", n, SCENARIO[CASES[s].scenario],
                 CASES[s].hybrid ? "_hybrid" : "", CASES[s].tiny ? "_tiny" : "");
        begin(label);

        double *q = vec(7 * m), *qm = vec(7 * m), *qp = vec(7 * m), *want = vec(nf), *again = vec(nf);
        long *shock = ivec(m);
        double tiny = 1e-30;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7400 + 100 * s + regen + SEED_SALT;
            hydro_state(q, m, CASES[s].scenario, &seed);
            /* face states: the cell state with independent 5% deviations, as left by a reconstruction */
            for (long i = 0; i < 7 * m; i++) {
                double w = i % 7 == GAMC ? 0.02 : 0.05;
                qm[i] = q[i] * (1 + unif(&seed, -w, w));
                qp[i] = q[i] * (1 + unif(&seed, -w, w));
            }
            for (long i = 0; i < m; i++)
                shock[i] = rand_r(&seed) % 10 < 3;
            if (CASES[s].tiny) {
                int v = CASES[s].tiny == 1 ? DENS : PRES;
                tiny = 1.1 * fmin(hydro_min(qm, m, v), hydro_min(qp, m, v));
            }
            ref_spark_riemann(n, qm, qp, shock, CASES[s].hybrid, tiny, want);
            double *a = perturbed(qm, 7 * m, &seed), *b = perturbed(qp, 7 * m, &seed);
            ref_spark_riemann(n, a, b, shock, CASES[s].hybrid, tiny, again);
            ok = stable(again, want, nf);
            vec_free(a); vec_free(b);
        }
        report_regen(label, regen, ok);

        double *qm0 = copy(qm, 7 * m), *qp0 = copy(qp, 7 * m), *flux = vec(nf);
        long *shock0 = icopy(shock, m);
        ABI_CALL(spark_riemann, n, qm, qp, shock, CASES[s].hybrid, tiny, flux);
        expect_abi();

        expect_close_2d("flux", flux, want, n + 1, 5);
        expect_unchanged("qm", qm, qm0, 7 * m);
        expect_unchanged("qp", qp, qp0, 7 * m);
        iexpect_unchanged("shock", shock, shock0, m);
        expect_guards("qm", qm, 7 * m);
        expect_guards("qp", qp, 7 * m);
        iexpect_guards("shock", shock, m);
        expect_guards("flux", flux, nf);
        end();

        vec_free(q); vec_free(qm); vec_free(qp); vec_free(qm0); vec_free(qp0); vec_free(flux);
        vec_free(want); vec_free(again); ivec_free(shock); ivec_free(shock0);
    }
    return failed_sizes;
}
