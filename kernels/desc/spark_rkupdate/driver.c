#include "hydro.h"

void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1,
                    double c2, double c3, double smalldens, double smalle);
void ref_spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1,
                        double c2, double c3, double smalldens, double smalle);

/* Runge-Kutta stage coefficients (the last row is replaced by random ones) */
static const double COEF[5][3] = {{1, 0, 1}, {0.5, 0.5, 0.5}, {0.75, 0.25, 0.25}, {1.0 / 3, 2.0 / 3, 2.0 / 3}, {0}};

/* floors: large fluxes and high floors, so that both energy floors and the density floor are used */
#ifdef HELDOUT
static const struct {
    long n;
    int scenario, coef, floors;
} CASES[] = {{4, TUBE, 0, 0}, {6, SMOOTH, 1, 1}, {7, SOD, 2, 0}, {9, STRONG, 2, 0}, {13, SUPERSONIC, 3, 1}, {31, CONTACT, 1, 0}, {32, VORTEX, 4, 0}, {63, NEARFLOOR, 0, 1}, {65, TUBE, 4, 0}, {127, SMOOTH, 2, 1}, {129, TUBE, 0, 0}, {255, SMOOTH, 1, 1}, {256, SOD, 2, 0}, {257, STRONG, 2, 0}, {511, SUPERSONIC, 3, 1}, {513, CONTACT, 1, 0}, {1023, VORTEX, 4, 0}, {1025, NEARFLOOR, 0, 1}, {2049, TUBE, 4, 0}, {4099, SMOOTH, 2, 1}};
#else
static const struct {
    long n;
    int scenario, coef, floors;
} CASES[] = {{1, TUBE, 0, 0}, {2, SMOOTH, 1, 1}, {3, SOD, 2, 0}, {5, STRONG, 2, 0}, {33, SUPERSONIC, 3, 1},
             {40, CONTACT, 1, 0}, {100, VORTEX, 4, 0}, {60, NEARFLOOR, 0, 1}, {128, TUBE, 4, 0},
             {1000, SMOOTH, 2, 1}};
#endif

static void state6(double *out, const double *cell)
{
    double r = cell[DENS], e = cell[RHOE] / r;
    out[0] = r;
    out[1] = cell[VELX];
    out[2] = cell[VELY];
    out[3] = cell[VELZ];
    out[4] = e + 0.5 * (cell[VELX] * cell[VELX] + cell[VELY] * cell[VELY] + cell[VELZ] * cell[VELZ]);
    out[5] = e;
}

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, nf = 5 * (n + 1);
        char label[48];
        snprintf(label, sizeof label, "n%ld_%s_c%d%s", n, SCENARIO[CASES[s].scenario], CASES[s].coef,
                 CASES[s].floors ? "_floors" : "");
        begin(label);

        double *q = vec(7 * n), *s0 = vec(6 * n), *st = vec(6 * n), *flux = vec(nf);
        double *want = vec(6 * n), *again = vec(6 * n);
        double c[3], dt = 0, dx = 1, smalldens = 1e-12, smalle = 1e-10;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 7700 + 100 * s + regen + SEED_SALT;
            hydro_state(q, n, CASES[s].scenario, &seed);
            for (long i = 0; i < n; i++) {
                state6(s0 + 6 * i, q + 7 * i);
                for (int v = 0; v < 6; v++)
                    st[6 * i + v] = s0[6 * i + v] * (1 + unif(&seed, -0.05, 0.05));
            }
            double amp = CASES[s].floors ? 30 : 1;
            for (long i = 0; i < nf; i++)
                flux[i] = amp * unif(&seed, -1, 1) * (i % 5 == 4 ? 5 : 1);
            for (int k = 0; k < 3; k++)
                c[k] = CASES[s].coef < 4 ? COEF[CASES[s].coef][k] : unif(&seed, 0, 1);
            dx = logunif(&seed, 1e-3, 1);
            dt = unif(&seed, 0.05, 0.5) * dx;
            if (CASES[s].floors)
                smalldens = smalle = 0.5;
            memcpy(want, st, 6 * n * sizeof *want);
            ref_spark_rkupdate(n, s0, want, flux, dt, dx, c[0], c[1], c[2], smalldens, smalle);
            double *a = perturbed(s0, 6 * n, &seed), *b = perturbed(st, 6 * n, &seed), *f = perturbed(flux, nf, &seed);
            memcpy(again, b, 6 * n * sizeof *again);
            ref_spark_rkupdate(n, a, again, f, dt, dx, c[0], c[1], c[2], smalldens, smalle);
            ok = stable(again, want, 6 * n);
            vec_free(a); vec_free(b); vec_free(f);
        }
        report_regen(label, regen, ok);

        double *s00 = copy(s0, 6 * n), *flux0 = copy(flux, nf);
        ABI_CALL(spark_rkupdate, n, s0, st, flux, dt, dx, c[0], c[1], c[2], smalldens, smalle);
        expect_abi();

        expect_close_2d("s", st, want, n, 6);
        expect_unchanged("s0", s0, s00, 6 * n);
        expect_unchanged("flux", flux, flux0, nf);
        expect_guards("s0", s0, 6 * n);
        expect_guards("s", st, 6 * n);
        expect_guards("flux", flux, nf);
        end();

        vec_free(q); vec_free(s0); vec_free(s00); vec_free(st); vec_free(flux); vec_free(flux0);
        vec_free(want); vec_free(again);
    }
    return failed_sizes;
}
