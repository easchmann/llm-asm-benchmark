/*
 * ni_faceflux : x-direction face fluxes of a compressible-flow solver
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * q   : primitive state of cells -3..n+2, 7 doubles/cell
 *       (rho, u, v, w, p, gamma, eps),  q[7*(i+3)+v]
 * shock : shock[i+1] for cell i
 * flux : face fluxes, flux[5*f + (mass,px,py,pz,E)], f = 0..n
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x2F8, %rsp

        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8,  %rbx
        movsd   %xmm0, -0x38(%rbp)
        movsd   %xmm1, -0x40(%rbp)
        movsd   %xmm2, -0x48(%rbp)
        movsd   %xmm3, -0x50(%rbp)

        xorq    %r9, %r9

.Lface:
        movq    %r9, %rax
        imulq   $56, %rax
        leaq    112(%r13,%rax), %r11            /* base of cell A = f-1 */

        xorq    %r8, %r8
.Lcell:
        movq    %r8, %rax
        imulq   $56, %rax
        leaq    (%r11,%rax), %r10               /* base of cell C */

        /* ---- flattening factor ---- */
        movsd   88(%r10), %xmm0
        subsd   -24(%r10), %xmm0
        movsd   .Labs(%rip), %xmm9
        andpd   %xmm9, %xmm0
        movsd   %xmm0, -0xE0(%rbp)
        movsd   144(%r10), %xmm1
        subsd   -80(%r10), %xmm1
        andpd   %xmm9, %xmm1
        maxsd   .Leta(%rip), %xmm1
        divsd   %xmm1, %xmm0

        movsd   32(%r10), %xmm2
        mulsd   40(%r10), %xmm2
        movsd   -0xE0(%rbp), %xmm3
        divsd   %xmm2, %xmm3

        movsd   .L085(%rip), %xmm4
        subsd   %xmm0, %xmm4
        mulsd   .Lten(%rip), %xmm4
        maxsd   .Lzero(%rip), %xmm4
        minsd   .Lone(%rip), %xmm4

        movsd   64(%r10), %xmm5
        comisd  8(%r10), %xmm5
        jae     .Lflat1
        movsd   .L075(%rip), %xmm5
        subsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        maxsd   .Lzero(%rip), %xmm5
        minsd   .Lone(%rip), %xmm5
        maxsd   %xmm4, %xmm5
        movsd   %xmm5, -0x58(%rbp)
        jmp     .Lfldone
.Lflat1:
        movsd   .Lone(%rip), %xmm5
        movsd   %xmm5, -0x58(%rbp)
.Lfldone:
        movsd   .Lone(%rip), %xmm0
        subsd   -0x58(%rbp), %xmm0
        movsd   %xmm0, -0x60(%rbp)

        /* ---- WENO reconstruction of 7 vars ---- */
        xorq    %rax, %rax
.Lvar:
        movsd   -112(%r10,%rax), %xmm3
        movsd   -56(%r10,%rax), %xmm4
        movsd   (%r10,%rax), %xmm5
        movsd   56(%r10,%rax), %xmm6
        movsd   112(%r10,%rax), %xmm7
        movsd   %xmm5, -0x68(%rbp)

        /* beta1 */
        movsd   %xmm3, %xmm8
        addsd   %xmm5, %xmm8
        movsd   %xmm4, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm3, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm9
        movsd   %xmm8, %xmm11
        mulsd   %xmm8, %xmm11
        mulsd   .L1312(%rip), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   %xmm9, %xmm12
        mulsd   .L025(%rip), %xmm12
        addsd   %xmm12, %xmm11

        /* beta2 */
        movsd   %xmm4, %xmm8
        addsd   %xmm6, %xmm8
        movsd   %xmm5, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm4, %xmm9
        subsd   %xmm6, %xmm9
        movsd   %xmm8, %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   .L1312(%rip), %xmm12
        movsd   %xmm9, %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   .L025(%rip), %xmm13
        addsd   %xmm13, %xmm12

        /* beta3 */
        movsd   %xmm5, %xmm8
        addsd   %xmm7, %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        addsd   %xmm5, %xmm9
        movsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm7, %xmm9
        movsd   %xmm8, %xmm13
        mulsd   %xmm8, %xmm13
        mulsd   .L1312(%rip), %xmm13
        movsd   %xmm9, %xmm14
        mulsd   %xmm9, %xmm14
        mulsd   .L025(%rip), %xmm14
        addsd   %xmm14, %xmm13

        /* tau5 */
        movsd   %xmm11, %xmm8
        subsd   %xmm13, %xmm8
        movsd   .Labs(%rip), %xmm9
        andpd   %xmm9, %xmm8
        movsd   %xmm8, -0x70(%rbp)

        /* t_k = 1 + tau5/(beta_k + 1e-36) */
        movsd   %xmm11, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x78(%rbp)

        movsd   %xmm12, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x80(%rbp)

        movsd   %xmm13, %xmm9
        addsd   .L1em36(%rip), %xmm9
        movsd   -0x70(%rbp), %xmm10
        divsd   %xmm9, %xmm10
        addsd   .Lone(%rip), %xmm10
        movsd   %xmm10, -0x88(%rbp)

        /* P stencils */
        movsd   %xmm3, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm4, %xmm9
        mulsd   .L76(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L116(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -0x90(%rbp)

        movsd   %xmm4, %xmm8
        mulsd   .L16(%rip), %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L56(%rip), %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm6, %xmm8
        mulsd   .L13(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, -0x98(%rbp)

        movsd   %xmm5, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L56(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm7, %xmm9
        mulsd   .L16(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, -0xA0(%rbp)

        /* M stencils */
        movsd   %xmm3, %xmm8
        mulsd   .L16(%rip), %xmm8
        movsd   %xmm4, %xmm9
        mulsd   .L56(%rip), %xmm9
        subsd   %xmm8, %xmm9
        movsd   %xmm5, %xmm8
        mulsd   .L13(%rip), %xmm8
        addsd   %xmm8, %xmm9
        movsd   %xmm9, -0xA8(%rbp)

        movsd   %xmm4, %xmm8
        mulsd   .L13(%rip), %xmm8
        movsd   %xmm5, %xmm9
        mulsd   .L56(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L16(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm8, -0xB0(%rbp)

        movsd   %xmm5, %xmm8
        mulsd   .L116(%rip), %xmm8
        movsd   %xmm6, %xmm9
        mulsd   .L76(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm7, %xmm9
        mulsd   .L13(%rip), %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm8, -0xB8(%rbp)

        /* plus weights: 0.1, 0.6, 0.3 */
        movsd   -0x78(%rbp), %xmm8
        mulsd   .L01(%rip), %xmm8
        movsd   -0x80(%rbp), %xmm9
        mulsd   .L06(%rip), %xmm9
        movsd   -0x88(%rbp), %xmm10
        mulsd   .L03(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   -0x90(%rbp), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   -0x98(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm10, %xmm12
        mulsd   -0xA0(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, -0xC0(%rbp)
        movsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, -0xC8(%rbp)

        /* minus weights: 0.3, 0.6, 0.1 */
        movsd   -0x78(%rbp), %xmm8
        mulsd   .L03(%rip), %xmm8
        movsd   -0x80(%rbp), %xmm9
        mulsd   .L06(%rip), %xmm9
        movsd   -0x88(%rbp), %xmm10
        mulsd   .L01(%rip), %xmm10
        movsd   %xmm8, %xmm11
        mulsd   -0xA8(%rbp), %xmm11
        movsd   %xmm9, %xmm12
        mulsd   -0xB0(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm10, %xmm12
        mulsd   -0xB8(%rbp), %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm11, -0xD0(%rbp)
        movsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, -0xD8(%rbp)

        /* q+ and q- */
        movsd   -0xC0(%rbp), %xmm12
        divsd   -0xC8(%rbp), %xmm12
        mulsd   -0x58(%rbp), %xmm12
        movsd   -0x68(%rbp), %xmm0
        mulsd   -0x60(%rbp), %xmm0
        addsd   %xmm0, %xmm12

        movsd   -0xD0(%rbp), %xmm13
        divsd   -0xD8(%rbp), %xmm13
        mulsd   -0x58(%rbp), %xmm13
        addsd   %xmm0, %xmm13

        /* monotonicity */
        movsd   %xmm12, %xmm0
        subsd   -0x68(%rbp), %xmm0
        movsd   -0x68(%rbp), %xmm1
        subsd   %xmm13, %xmm1
        mulsd   %xmm1, %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jbe     .Ldrop
        testq   %r8, %r8
        jnz     .Lstm
        movsd   %xmm12, -0x170(%rbp,%rax)
        jmp     .Lvarnext
.Lstm:
        movsd   %xmm13, -0x1A8(%rbp,%rax)
        jmp     .Lvarnext
.Ldrop:
        testq   %r8, %r8
        jnz     .Lstm0
        movsd   -0x68(%rbp), %xmm0
        movsd   %xmm0, -0x170(%rbp,%rax)
        jmp     .Lvarnext
.Lstm0:
        movsd   -0x68(%rbp), %xmm0
        movsd   %xmm0, -0x1A8(%rbp,%rax)
.Lvarnext:
        addq    $8, %rax
        cmpq    $56, %rax
        jb      .Lvar

        addq    $1, %r8
        cmpq    $1, %r8
        jbe     .Lcell

        /* shock markers */
        movq    (%r14,%r9,8), %rax
        movq    8(%r14,%r9,8), %rcx
        orq     %rcx, %rax
        movq    %rax, -0x30(%rbp)

        /* floor density and pressure */
        movsd   -0x40(%rbp), %xmm0
        maxsd   -0x170(%rbp), %xmm0
        movsd   %xmm0, -0x170(%rbp)
        movsd   -0x48(%rbp), %xmm0
        maxsd   -0x150(%rbp), %xmm0
        movsd   %xmm0, -0x150(%rbp)
        movsd   -0x40(%rbp), %xmm0
        maxsd   -0x1A8(%rbp), %xmm0
        movsd   %xmm0, -0x1A8(%rbp)
        movsd   -0x48(%rbp), %xmm0
        maxsd   -0x188(%rbp), %xmm0
        movsd   %xmm0, -0x188(%rbp)

        /* degenerate check */
        movsd   -0x170(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x150(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x1A8(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux
        movsd   -0x188(%rbp), %xmm0
        ucomisd -0x38(%rbp), %xmm0
        jb      .Lzeroflux

        /* U_L, F_L */
        movsd   -0x170(%rbp), %xmm0
        movsd   %xmm0, -0x1D0(%rbp)
        mulsd   -0x168(%rbp), %xmm0
        movsd   %xmm0, -0x1C8(%rbp)
        movsd   %xmm0, -0x220(%rbp)
        movsd   -0x170(%rbp), %xmm0
        mulsd   -0x160(%rbp), %xmm0
        movsd   %xmm0, -0x1C0(%rbp)
        movsd   -0x1C8(%rbp), %xmm0
        mulsd   -0x160(%rbp), %xmm0
        movsd   %xmm0, -0x210(%rbp)
        movsd   -0x170(%rbp), %xmm0
        mulsd   -0x158(%rbp), %xmm0
        movsd   %xmm0, -0x1B8(%rbp)
        movsd   -0x1C8(%rbp), %xmm0
        mulsd   -0x158(%rbp), %xmm0
        movsd   %xmm0, -0x208(%rbp)

        movsd   -0x168(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -0x160(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -0x158(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   -0x170(%rbp), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   -0x140(%rbp), %xmm0
        movsd   %xmm0, -0x1B0(%rbp)

        movsd   -0x1C8(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        addsd   -0x150(%rbp), %xmm1
        movsd   %xmm1, -0x218(%rbp)
        movsd   %xmm0, %xmm1
        addsd   -0x150(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        movsd   %xmm1, -0x200(%rbp)

        /* U_R, F_R */
        movsd   -0x1A8(%rbp), %xmm0
        movsd   %xmm0, -0x1F8(%rbp)
        mulsd   -0x1A0(%rbp), %xmm0
        movsd   %xmm0, -0x1F0(%rbp)
        movsd   %xmm0, -0x248(%rbp)
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x198(%rbp), %xmm0
        movsd   %xmm0, -0x1E8(%rbp)
        movsd   -0x1F0(%rbp), %xmm0
        mulsd   -0x198(%rbp), %xmm0
        movsd   %xmm0, -0x238(%rbp)
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x190(%rbp), %xmm0
        movsd   %xmm0, -0x1E0(%rbp)
        movsd   -0x1F0(%rbp), %xmm0
        mulsd   -0x190(%rbp), %xmm0
        movsd   %xmm0, -0x230(%rbp)

        movsd   -0x1A0(%rbp), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   -0x198(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   -0x190(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   -0x1A8(%rbp), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   -0x178(%rbp), %xmm0
        movsd   %xmm0, -0x1D8(%rbp)

        movsd   -0x1F0(%rbp), %xmm1
        mulsd   -0x1A0(%rbp), %xmm1
        addsd   -0x188(%rbp), %xmm1
        movsd   %xmm1, -0x240(%rbp)
        movsd   %xmm0, %xmm1
        addsd   -0x188(%rbp), %xmm1
        mulsd   -0x1A0(%rbp), %xmm1
        movsd   %xmm1, -0x228(%rbp)

        /* signal speeds */
        movsd   -0x148(%rbp), %xmm0
        mulsd   -0x150(%rbp), %xmm0
        divsd   -0x170(%rbp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   -0x180(%rbp), %xmm1
        mulsd   -0x188(%rbp), %xmm1
        divsd   -0x1A8(%rbp), %xmm1
        sqrtsd  %xmm1, %xmm1

        movsd   -0x168(%rbp), %xmm2
        subsd   %xmm0, %xmm2
        movsd   -0x1A0(%rbp), %xmm3
        subsd   %xmm1, %xmm3
        movsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4
        movsd   %xmm4, -0x108(%rbp)

        movsd   -0x168(%rbp), %xmm2
        addsd   %xmm0, %xmm2
        movsd   -0x1A0(%rbp), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm2, %xmm4
        maxsd   %xmm3, %xmm4
        movsd   %xmm4, -0x110(%rbp)

        /* N_L, N_R */
        movsd   -0x108(%rbp), %xmm6
        subsd   -0x168(%rbp), %xmm6
        movsd   %xmm6, -0xE8(%rbp)
        movsd   -0x110(%rbp), %xmm7
        subsd   -0x1A0(%rbp), %xmm7
        movsd   %xmm7, -0xF0(%rbp)

        /* q* */
        movsd   -0x1A8(%rbp), %xmm0
        mulsd   -0x1A0(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x170(%rbp), %xmm1
        mulsd   -0x168(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        addsd   -0x150(%rbp), %xmm0
        subsd   -0x188(%rbp), %xmm0
        movsd   -0x1A8(%rbp), %xmm2
        mulsd   %xmm7, %xmm2
        movsd   -0x170(%rbp), %xmm3
        mulsd   %xmm6, %xmm3
        subsd   %xmm3, %xmm2
        divsd   %xmm2, %xmm0
        movsd   %xmm0, -0xF8(%rbp)

        /* D_L, D_R */
        movsd   -0x108(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -0x120(%rbp)
        movsd   -0x110(%rbp), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, -0x128(%rbp)

        /* p* */
        movsd   %xmm0, %xmm1
        subsd   -0x168(%rbp), %xmm1
        mulsd   -0x170(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        addsd   -0x150(%rbp), %xmm1
        movsd   %xmm1, -0x100(%rbp)

        /* flux selection */
        xorq    %rcx, %rcx
        testq   %r15, %r15
        je      .L_start_choice
        cmpq    $0, -0x30(%rbp)
        je      .L_start_choice
        movq    $1, %rcx
.L_start_choice:
        testq   %rcx, %rcx
        jne     .Lhyb_choice

        /* HLLC selection */
        movsd   -0x108(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselL
        movsd   -0xF8(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselLs
        movsd   -0x110(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LselRs
        jmp     .LselR

.Lhyb_choice:
        movsd   -0x108(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        ja      .LselL
        movsd   -0x110(%rbp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jb      .LselR
        jmp     .Lselmix

.LselL:
        movsd   -0x220(%rbp), %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   -0x218(%rbp), %xmm0
        movsd   %xmm0, -0x308(%rbp)
        movsd   -0x210(%rbp), %xmm0
        movsd   %xmm0, -0x300(%rbp)
        movsd   -0x208(%rbp), %xmm0
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   -0x200(%rbp), %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

.LselR:
        movsd   -0x248(%rbp), %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   -0x240(%rbp), %xmm0
        movsd   %xmm0, -0x308(%rbp)
        movsd   -0x238(%rbp), %xmm0
        movsd   %xmm0, -0x300(%rbp)
        movsd   -0x230(%rbp), %xmm0
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   -0x228(%rbp), %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

.LselLs:
        movsd   -0x170(%rbp), %xmm1
        mulsd   -0xE8(%rbp), %xmm1
        divsd   -0x120(%rbp), %xmm1

        movsd   %xmm1, %xmm2
        subsd   -0x1D0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x220(%rbp), %xmm2
        movsd   %xmm2, -0x310(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0xF8(%rbp), %xmm2
        subsd   -0x1C8(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x218(%rbp), %xmm2
        movsd   %xmm2, -0x308(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x160(%rbp), %xmm2
        subsd   -0x1C0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x210(%rbp), %xmm2
        movsd   %xmm2, -0x300(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x158(%rbp), %xmm2
        subsd   -0x1B8(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x208(%rbp), %xmm2
        movsd   %xmm2, -0x2F8(%rbp)

        movsd   -0x1B0(%rbp), %xmm2
        mulsd   -0xE8(%rbp), %xmm2
        movsd   -0x100(%rbp), %xmm3
        mulsd   -0xF8(%rbp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   -0x150(%rbp), %xmm3
        mulsd   -0x168(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   -0x120(%rbp), %xmm2
        subsd   -0x1B0(%rbp), %xmm2
        mulsd   -0x108(%rbp), %xmm2
        addsd   -0x200(%rbp), %xmm2
        movsd   %xmm2, -0x2F0(%rbp)
        jmp     .Lvisc

.LselRs:
        movsd   -0x1A8(%rbp), %xmm1
        mulsd   -0xF0(%rbp), %xmm1
        divsd   -0x128(%rbp), %xmm1

        movsd   %xmm1, %xmm2
        subsd   -0x1F8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x248(%rbp), %xmm2
        movsd   %xmm2, -0x310(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0xF8(%rbp), %xmm2
        subsd   -0x1F0(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x240(%rbp), %xmm2
        movsd   %xmm2, -0x308(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x198(%rbp), %xmm2
        subsd   -0x1E8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x238(%rbp), %xmm2
        movsd   %xmm2, -0x300(%rbp)

        movsd   %xmm1, %xmm2
        mulsd   -0x190(%rbp), %xmm2
        subsd   -0x1E0(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x230(%rbp), %xmm2
        movsd   %xmm2, -0x2F8(%rbp)

        movsd   -0x1D8(%rbp), %xmm2
        mulsd   -0xF0(%rbp), %xmm2
        movsd   -0x100(%rbp), %xmm3
        mulsd   -0xF8(%rbp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   -0x188(%rbp), %xmm3
        mulsd   -0x1A0(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   -0x128(%rbp), %xmm2
        subsd   -0x1D8(%rbp), %xmm2
        mulsd   -0x110(%rbp), %xmm2
        addsd   -0x228(%rbp), %xmm2
        movsd   %xmm2, -0x2F0(%rbp)
        jmp     .Lvisc

.Lselmix:
        movsd   -0x110(%rbp), %xmm7
        movsd   -0x108(%rbp), %xmm6
        movsd   %xmm7, %xmm5
        subsd   %xmm6, %xmm5
        movsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm8

        movsd   -0x220(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x248(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1F8(%rbp), %xmm1
        subsd   -0x1D0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x310(%rbp)

        movsd   -0x218(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x240(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1F0(%rbp), %xmm1
        subsd   -0x1C8(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x308(%rbp)

        movsd   -0x210(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x238(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1E8(%rbp), %xmm1
        subsd   -0x1C0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x300(%rbp)

        movsd   -0x208(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x230(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1E0(%rbp), %xmm1
        subsd   -0x1B8(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x2F8(%rbp)

        movsd   -0x200(%rbp), %xmm0
        mulsd   %xmm7, %xmm0
        movsd   -0x228(%rbp), %xmm1
        mulsd   %xmm6, %xmm1
        subsd   %xmm1, %xmm0
        movsd   -0x1D8(%rbp), %xmm1
        subsd   -0x1B0(%rbp), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, -0x2F0(%rbp)
        jmp     .Lvisc

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, -0x310(%rbp)
        movsd   %xmm0, -0x308(%rbp)
        movsd   %xmm0, -0x300(%rbp)
        movsd   %xmm0, -0x2F8(%rbp)
        movsd   %xmm0, -0x2F0(%rbp)

.Lvisc:
        movq    %r9, %rax
        imulq   $56, %rax
        leaq    112(%r13,%rax), %r10
        leaq    56(%r10), %r11

        /* W_A */
        movsd   (%r10), %xmm0
        movsd   %xmm0, -0x2C0(%rbp)
        mulsd   8(%r10), %xmm0
        movsd   %xmm0, -0x2B8(%rbp)
        movsd   (%r10), %xmm0
        mulsd   16(%r10), %xmm0
        movsd   %xmm0, -0x2B0(%rbp)
        movsd   (%r10), %xmm0
        mulsd   24(%r10), %xmm0
        movsd   %xmm0, -0x2A8(%rbp)
        movsd   8(%r10), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%r10), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r10), %xmm0
        movsd   %xmm0, -0x2A0(%rbp)

        /* W_B */
        movsd   (%r11), %xmm0
        movsd   %xmm0, -0x2E8(%rbp)
        mulsd   8(%r11), %xmm0
        movsd   %xmm0, -0x2E0(%rbp)
        movsd   (%r11), %xmm0
        mulsd   16(%r11), %xmm0
        movsd   %xmm0, -0x2D8(%rbp)
        movsd   (%r11), %xmm0
        mulsd   24(%r11), %xmm0
        movsd   %xmm0, -0x2D0(%rbp)
        movsd   8(%r11), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   (%r11), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r11), %xmm0
        movsd   %xmm0, -0x2C8(%rbp)

        /* nu */
        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        maxsd   .Lzero(%rip), %xmm0
        mulsd   -0x50(%rbp), %xmm0
        movsd   %xmm0, -0x118(%rbp)

        /* output */
        movq    %r9, %rax
        imulq   $40, %rax
        leaq    (%rbx,%rax), %r10
        xorq    %rdx, %rdx
.Lout:
        movsd   -0x310(%rbp,%rdx), %xmm0
        movsd   -0x2C0(%rbp,%rdx), %xmm1
        subsd   -0x2E8(%rbp,%rdx), %xmm1
        mulsd   -0x118(%rbp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r10,%rdx)
        addq    $8, %rdx
        cmpq    $40, %rdx
        jb      .Lout

        incq    %r9
        cmpq    %r12, %r9
        jle     .Lface

        addq    $0x2F8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .p2align 3
.Lzero: .double 0.0
.Lone:  .double 1.0
.Lhalf: .double 0.5
.L025:  .double 0.25
.L085:  .double 0.85
.L075:  .double 0.75
.Lten:  .double 10.0
.L01:   .double 0.1
.L06:   .double 0.6
.L03:   .double 0.3
.L1312: .double 1.08333333333333333333          /* 13/12 */
.L13:   .double 0.33333333333333333333          /* 1/3   */
.L56:   .double 0.83333333333333333333          /* 5/6   */
.L76:   .double 1.16666666666666666667          /* 7/6   */
.L116:  .double 1.83333333333333333333          /* 11/6  */
.L16:   .double 0.16666666666666666667          /* 1/6   */
.Leta:  .double 1.0e-99
.L1em36:.double 1.0e-36
.Labs:  .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
