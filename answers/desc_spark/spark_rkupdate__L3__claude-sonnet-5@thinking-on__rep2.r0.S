/* spark_rkupdate - x86-64 SysV AT&T syntax
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: n=rdi, s0=rsi, s=rdx, flux=rcx
 * FP args:      dt=xmm0, dx=xmm1, c1=xmm2, c2=xmm3, c3=xmm4,
 *               smalldens=xmm5, smalle=xmm6
 */

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    /* factor = c3 * dt / dx  -> xmm7
       persistent regs for the loop: c1=xmm2, c2=xmm3, smalldens=xmm5,
       smalle=xmm6, factor=xmm7 */
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7

.Lloop:
    /* ---- mass ---- */
    movsd   (%rsi), %xmm13          /* d0 */
    mulsd   %xmm2, %xmm13           /* c1*d0 */
    movsd   (%rdx), %xmm15          /* d1 */
    mulsd   %xmm3, %xmm15           /* c2*d1 */
    addsd   %xmm15, %xmm13
    movsd   (%rcx), %xmm14          /* fluxL0 */
    movsd   40(%rcx), %xmm15        /* fluxR0 */
    subsd   %xmm14, %xmm15          /* fluxR0 - fluxL0 */
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13          /* combined mass */
    maxsd   %xmm5, %xmm13           /* clamp smalldens */
    movapd  %xmm13, %xmm8           /* res_dens */

    /* ---- x-momentum ---- */
    movsd   (%rsi), %xmm13          /* d0 */
    movsd   8(%rsi), %xmm14         /* vx0 */
    mulsd   %xmm14, %xmm13          /* d0*vx0 */
    mulsd   %xmm2, %xmm13
    movsd   (%rdx), %xmm14          /* d1 */
    movsd   8(%rdx), %xmm15         /* vx1 */
    mulsd   %xmm15, %xmm14          /* d1*vx1 */
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   8(%rcx), %xmm14         /* fluxL1 */
    movsd   48(%rcx), %xmm15        /* fluxR1 */
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    divsd   %xmm8, %xmm13           /* / newdens */
    movapd  %xmm13, %xmm9           /* res_velx */

    /* ---- y-momentum ---- */
    movsd   (%rsi), %xmm13
    movsd   16(%rsi), %xmm14
    mulsd   %xmm14, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   (%rdx), %xmm14
    movsd   16(%rdx), %xmm15
    mulsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   16(%rcx), %xmm14
    movsd   56(%rcx), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    divsd   %xmm8, %xmm13
    movapd  %xmm13, %xmm10          /* res_vely */

    /* ---- z-momentum ---- */
    movsd   (%rsi), %xmm13
    movsd   24(%rsi), %xmm14
    mulsd   %xmm14, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   (%rdx), %xmm14
    movsd   24(%rdx), %xmm15
    mulsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   24(%rcx), %xmm14
    movsd   64(%rcx), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    divsd   %xmm8, %xmm13
    movapd  %xmm13, %xmm11          /* res_velz */

    /* ---- energy (total energy per mass) ---- */
    movsd   (%rsi), %xmm13
    movsd   32(%rsi), %xmm14
    mulsd   %xmm14, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   (%rdx), %xmm14
    movsd   32(%rdx), %xmm15
    mulsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   32(%rcx), %xmm14
    movsd   72(%rcx), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    divsd   %xmm8, %xmm13
    maxsd   %xmm6, %xmm13           /* clamp smalle */
    movapd  %xmm13, %xmm12          /* res_etot */

    /* ---- internal energy per mass ---- */
    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13           /* velx^2 */
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14          /* vely^2 */
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14          /* velz^2 */
    addsd   %xmm14, %xmm13          /* sumsq */
    movsd   .LChalf(%rip), %xmm14
    mulsd   %xmm14, %xmm13          /* 0.5*sumsq */
    movapd  %xmm12, %xmm14          /* etot */
    subsd   %xmm13, %xmm14          /* eint raw */
    maxsd   %xmm6, %xmm14           /* clamp smalle */

    /* ---- store results ---- */
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    /* ---- advance pointers / loop ---- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

    ret
    .size spark_rkupdate, .-spark_rkupdate
