/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV AMD64 register assignment on entry:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Only caller-saved registers are used, so no stack frame is needed.
 */

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    /* xmm7 = g = c3 * (dt / dx) */
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7

    /* xmm4 = 0.5 */
    movabs  $0x3FE0000000000000, %rax
    movq    %rax, %xmm4

    xorl    %r8d, %r8d              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    /* r9  = 48*i : byte offset of cell i in s0 and s */
    /* r10 = 40*i : byte offset of face i in flux    */
    leaq    (%r8,%r8,2), %r9
    shlq    $4, %r9
    leaq    (%r8,%r8,4), %r10
    shlq    $3, %r10

    leaq    (%rsi,%r9), %r11        /* r11 = &s0[6*i] */
    leaq    (%rdx,%r9), %rax        /* rax = &s[6*i]  */

    movsd   (%r11), %xmm9           /* r0 = s0 density */
    movsd   (%rax), %xmm10          /* r  = s density  */

    /* v = 0 : mass -> xmm11 */
    movapd  %xmm9, %xmm11
    mulsd   %xmm2, %xmm11           /* c1*r0 */
    movapd  %xmm10, %xmm0
    mulsd   %xmm3, %xmm0            /* c2*r */
    addsd   %xmm0, %xmm11
    movsd   40(%rcx,%r10), %xmm0    /* flux[face i+1][0] */
    subsd   (%rcx,%r10), %xmm0      /* - flux[face i][0] */
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm11           /* new mass */

    /* v = 1 : x-momentum -> xmm12 */
    movsd   8(%r11), %xmm12         /* s0[1] */
    mulsd   %xmm9, %xmm12           /* r0*s0[1] */
    mulsd   %xmm2, %xmm12           /* c1 * */
    movsd   8(%rax), %xmm0          /* s[1] */
    mulsd   %xmm10, %xmm0           /* r*s[1] */
    mulsd   %xmm3, %xmm0            /* c2 * */
    addsd   %xmm0, %xmm12
    movsd   48(%rcx,%r10), %xmm0    /* flux[face i+1][1] */
    subsd   8(%rcx,%r10), %xmm0     /* - flux[face i][1] */
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm12

    /* v = 2 : y-momentum -> xmm13 */
    movsd   16(%r11), %xmm13
    mulsd   %xmm9, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   16(%rax), %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm13
    movsd   56(%rcx,%r10), %xmm0
    subsd   16(%rcx,%r10), %xmm0
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm13

    /* v = 3 : z-momentum -> xmm14 */
    movsd   24(%r11), %xmm14
    mulsd   %xmm9, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   24(%rax), %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm14
    movsd   64(%rcx,%r10), %xmm0
    subsd   24(%rcx,%r10), %xmm0
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm14

    /* v = 4 : energy -> xmm15 */
    movsd   32(%r11), %xmm15
    mulsd   %xmm9, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   32(%rax), %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm15
    movsd   72(%rcx,%r10), %xmm0
    subsd   32(%rcx,%r10), %xmm0
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm15

    /* new density = max(M, smalldens) */
    maxsd   %xmm5, %xmm11

    /* velocities = momentum / rho, energy = max(E/rho, smalle) */
    divsd   %xmm11, %xmm12
    divsd   %xmm11, %xmm13
    divsd   %xmm11, %xmm14
    divsd   %xmm11, %xmm15
    maxsd   %xmm6, %xmm15

    /* eint = max(E - 0.5*(ux^2+uy^2+uz^2), smalle) */
    movapd  %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    movapd  %xmm13, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0            /* 0.5 * |u|^2 */
    movapd  %xmm15, %xmm1
    subsd   %xmm0, %xmm1
    maxsd   %xmm6, %xmm1            /* new internal energy */

    /* store s[i] */
    movsd   %xmm11, 0(%rax)
    movsd   %xmm12, 8(%rax)
    movsd   %xmm13, 16(%rax)
    movsd   %xmm14, 24(%rax)
    movsd   %xmm15, 32(%rax)
    movsd   %xmm1,  40(%rax)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
