/* spark_rkupdate - x86-64 SysV AT&T syntax
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer/pointer args: rdi=n, rsi=s0, rdx=s, rcx=flux
 * FP args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
 *          xmm5=smalldens, xmm6=smalle
 *
 * Cell layout (6 doubles): density, vx, vy, vz, q(total E/mass), e(internal)
 * Flux layout (5 doubles per face): mass, px, py, pz, energy
 */

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    /* theta = c3 * dt */
    mulsd   %xmm0, %xmm4        /* xmm4 = c3*dt = theta */

    movsd   %xmm4, %xmm10       /* theta  (persistent) */
    movsd   %xmm1, %xmm11       /* dx     (persistent) */
    movsd   %xmm2, %xmm8        /* a = c1 (persistent) */
    movsd   %xmm3, %xmm9        /* b = c2 (persistent) */
    movsd   %xmm5, %xmm12       /* smalldens (persistent) */
    movsd   %xmm6, %xmm13       /* smalle    (persistent) */

    movq    %rdi, %r8           /* counter = n */
    movq    %rsi, %r9           /* s0 ptr */
    movq    %rdx, %r10          /* s ptr */
    movq    %rcx, %r11          /* flux ptr (face i) */

    testq   %r8, %r8
    jle     .Ldone

.Lloop:
    /* ---- load s0 cell ---- */
    movsd   0(%r9), %xmm0        /* rho0 */
    movsd   8(%r9), %xmm1        /* vx0  */
    movsd   16(%r9), %xmm2       /* vy0  */
    movsd   24(%r9), %xmm3       /* vz0  */
    movsd   32(%r9), %xmm4       /* q0   */

    mulsd   %xmm0, %xmm1         /* px0 = rho0*vx0 */
    mulsd   %xmm0, %xmm2         /* py0 */
    mulsd   %xmm0, %xmm3         /* pz0 */
    mulsd   %xmm0, %xmm4         /* E0  = rho0*q0 */
    /* xmm0 = rho0 (mass0) */

    mulsd   %xmm8, %xmm0         /* a*mass0 */
    mulsd   %xmm8, %xmm1         /* a*px0   */
    mulsd   %xmm8, %xmm2         /* a*py0   */
    mulsd   %xmm8, %xmm3         /* a*pz0   */
    mulsd   %xmm8, %xmm4         /* a*E0    */

    /* ---- load s cell ---- */
    movsd   0(%r10), %xmm5       /* rho_s */
    movsd   8(%r10), %xmm6       /* vx_s  */
    mulsd   %xmm5, %xmm6         /* px_s */
    movsd   16(%r10), %xmm7      /* vy_s  */
    mulsd   %xmm5, %xmm7         /* py_s */
    movsd   24(%r10), %xmm14     /* vz_s  */
    mulsd   %xmm5, %xmm14        /* pz_s */
    movsd   32(%r10), %xmm15     /* q_s   */
    mulsd   %xmm5, %xmm15        /* E_s  */
    /* xmm5 = rho_s (mass_s) */

    mulsd   %xmm9, %xmm5         /* b*mass_s */
    mulsd   %xmm9, %xmm6         /* b*px_s   */
    mulsd   %xmm9, %xmm7         /* b*py_s   */
    mulsd   %xmm9, %xmm14        /* b*pz_s   */
    mulsd   %xmm9, %xmm15        /* b*E_s    */

    addsd   %xmm5, %xmm0         /* U.mass = a*U0.mass + b*Us.mass */
    addsd   %xmm6, %xmm1         /* U.px   */
    addsd   %xmm7, %xmm2         /* U.py   */
    addsd   %xmm14, %xmm3        /* U.pz   */
    addsd   %xmm15, %xmm4        /* U.E    */

    /* ---- subtract theta*DF for each component ---- */

    /* mass, offset 0 */
    movsd   0(%r11), %xmm5
    movsd   40(%r11), %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm0

    /* px, offset 8 */
    movsd   8(%r11), %xmm5
    movsd   48(%r11), %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm1

    /* py, offset 16 */
    movsd   16(%r11), %xmm5
    movsd   56(%r11), %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm2

    /* pz, offset 24 */
    movsd   24(%r11), %xmm5
    movsd   64(%r11), %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm3

    /* E, offset 32 */
    movsd   32(%r11), %xmm5
    movsd   72(%r11), %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm4

    /* now: xmm0=rho~, xmm1=m~x, xmm2=m~y, xmm3=m~z, xmm4=E~ */

    maxsd   %xmm12, %xmm0        /* rho+ = max(rho~, smalldens) */

    divsd   %xmm0, %xmm1         /* ux+ */
    divsd   %xmm0, %xmm2         /* uy+ */
    divsd   %xmm0, %xmm3         /* uz+ */
    divsd   %xmm0, %xmm4         /* E~/rho+ */
    maxsd   %xmm13, %xmm4        /* q+ = max(smalle, E~/rho+) */

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5         /* ux^2 */
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6         /* uy^2 */
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6         /* uz^2 */
    addsd   %xmm6, %xmm5
    mulsd   .LC_half(%rip), %xmm5 /* k+ = 0.5*|u+|^2 */

    movsd   %xmm4, %xmm6         /* q+ copy */
    subsd   %xmm5, %xmm6         /* q+ - k+ */
    maxsd   %xmm13, %xmm6        /* e+ = max(smalle, q+ - k+) */

    movsd   %xmm0, 0(%r10)
    movsd   %xmm1, 8(%r10)
    movsd   %xmm2, 16(%r10)
    movsd   %xmm3, 24(%r10)
    movsd   %xmm4, 32(%r10)
    movsd   %xmm6, 40(%r10)

    addq    $48, %r9
    addq    $48, %r10
    addq    $40, %r11
    decq    %r8
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate
