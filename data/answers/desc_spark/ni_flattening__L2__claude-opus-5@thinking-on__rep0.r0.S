/* ni_flattening: flattening coefficients for a 1-D hydro state array
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   n    -> %rdi
 *   q    -> %rsi   (7 doubles per cell, cells -2 .. n+1)
 *   flat -> %rdx   (n doubles)
 *
 * cell i base pointer:  q + 56*(i+2)
 *   +  8 : u_i          + 32 : p_i          + 40 : gamma_i
 *   + 64 : u_{i+1}      + 88 : p_{i+1}      - 24 : p_{i-1}
 *   +144 : p_{i+2}      - 80 : p_{i-2}
 *
 * call-id: 265195
 */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    112(%rsi), %rax             /* base of cell 0 */
    xorq    %rcx, %rcx                  /* i = 0 */

    /* ---- constants ------------------------------------------------- */
    vmovsd  .LC085(%rip), %xmm8         /* 0.85                        */
    vmovsd  .LC075(%rip), %xmm12        /* 0.75                        */
    vmovsd  .LC025(%rip), %xmm7         /* 0.25                        */
    vsubsd  %xmm12, %xmm8, %xmm9        /* 0.85 - 0.75  (exact double) */
    vsubsd  %xmm7, %xmm12, %xmm13       /* 0.75 - 0.25  = 0.5          */
    vmovsd  .LCone(%rip), %xmm10        /* 1.0                         */
    vxorpd  %xmm11, %xmm11, %xmm11      /* 0.0                         */
    vmovsd  .LCeta(%rip), %xmm14        /* eta = 1e-99                 */
    vmovsd  .LCabs(%rip), %xmm15        /* 0x7fffffffffffffff          */

    .p2align 4
.Lloop:
    /* Delta p = |p_{i+1} - p_{i-1}| */
    vmovsd  88(%rax), %xmm0
    vsubsd  -24(%rax), %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0        /* xmm0 = dp */

    /* den = max(eta, |p_{i+2} - p_{i-2}|) */
    vmovsd  144(%rax), %xmm1
    vsubsd  -80(%rax), %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm14, %xmm1, %xmm1

    /* b = dp / den ;  a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
    vdivsd  %xmm1, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm8, %xmm2
    vdivsd  %xmm9, %xmm2, %xmm2
    vminsd  %xmm10, %xmm2, %xmm2
    vmaxsd  %xmm11, %xmm2, %xmm2        /* xmm2 = a */

    /* Z = dp / (gamma_i * p_i) */
    vmovsd  32(%rax), %xmm3
    vmulsd  40(%rax), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3         /* xmm3 = Z */

    /* f = max(a, min(1, (0.75 - Z)/(0.75 - 0.25))) */
    vsubsd  %xmm3, %xmm12, %xmm3
    vdivsd  %xmm13, %xmm3, %xmm3
    vminsd  %xmm10, %xmm3, %xmm3
    vmaxsd  %xmm2, %xmm3, %xmm3         /* xmm3 = candidate f */

    /* select: u_{i+1} < u_i ? f : 1.0 */
    vmovsd  64(%rax), %xmm4             /* u_{i+1} */
    vmovsd  8(%rax), %xmm5              /* u_i     */
    vcmpltsd %xmm5, %xmm4, %xmm6        /* mask = (u_{i+1} < u_i) */
    vblendvpd %xmm6, %xmm3, %xmm10, %xmm6

    vmovsd  %xmm6, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jne     .Lloop

.Lret:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC085: .double 0.85
.LC075: .double 0.75
.LC025: .double 0.25
.LCone: .double 1.0
.LCeta: .double 1e-99
.LCabs: .quad  0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
