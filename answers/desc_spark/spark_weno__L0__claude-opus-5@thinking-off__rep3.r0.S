/*
 * spark_weno - fifth-order WENO-Z reconstruction with flattening.
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 *   rdi = n       rsi = q        rdx = flat
 *   xmm0 = smalldens            xmm1 = smallpres
 *   rcx = qm      r8  = qp
 *
 * q stores cells -2 .. n+1 with 7 doubles per cell, so Q(i,v) lives at
 * q[7*(i+2)+v]; the byte stride between neighbouring cells is 56.
 * qm[7*i+v] / qp[7*i+v] are the left / right face values of cell i.
 *
 * Everything is scalar double precision and the operations are emitted in
 * the same order as the C reference, so results are bit-for-bit identical.
 *
 * x86-64 Linux, System V ABI, GNU as / AT&T syntax, SSE2+AVX (no AVX-512).
 */

        .section .rodata
        .align 16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
        .align 8
.LC1:       .double 1.0
.LC2:       .double 2.0
.LC3:       .double 3.0
.LC4:       .double 4.0
.LCq:       .double 0.25
.LC1312:    .double 1.0833333333333333333333333333333333
.LCtiny:    .double 1.0e-36
.LC01:      .double 0.1
.LC06:      .double 0.6
.LC03:      .double 0.3
.LC26:      .double 0.33333333333333333333333333333333
.LCm76:     .double -1.1666666666666666666666666666667
.LC116:     .double 1.8333333333333333333333333333333
.LCm16:     .double -0.16666666666666666666666666666667
.LC56:      .double 0.83333333333333333333333333333333

        .text
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        .cfi_startproc
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset 3, -16
        pushq   %rbp
        .cfi_def_cfa_offset 24
        .cfi_offset 6, -24
        pushq   %r12
        .cfi_def_cfa_offset 32
        .cfi_offset 12, -32
        pushq   %r13
        .cfi_def_cfa_offset 40
        .cfi_offset 13, -40
        pushq   %r14
        .cfi_def_cfa_offset 48
        .cfi_offset 14, -48
        pushq   %r15
        .cfi_def_cfa_offset 56
        .cfi_offset 15, -56
        subq    $40, %rsp              /* scratch: 0(%rsp)=f, 8(%rsp)=1-f */
        .cfi_def_cfa_offset 96

        movq    %rdi, %r9              /* n                             */
        movq    %rsi, %r12             /* &Q(i-2,0) = q + 56*i          */
        movq    %rdx, %r10             /* flat                          */
        movq    %rcx, %r11             /* qm                            */
        movq    %r8,  %rbx             /* qp                            */
        xorq    %r13, %r13             /* i = 0                         */
        xorq    %r14, %r14             /* 56*i                          */

        vmovsd  %xmm0, 16(%rsp)        /* smalldens                     */
        vmovsd  %xmm1, 24(%rsp)        /* smallpres                     */

/* ------------------------------ cell loop ------------------------------ */
.Lcell:
        vmovsd  (%r10,%r13,8), %xmm0   /* f                             */
        vmovsd  .LC1(%rip), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1    /* 1 - f                         */
        vmovsd  %xmm0, 0(%rsp)
        vmovsd  %xmm1, 8(%rsp)

        xorq    %rbp, %rbp             /* v = 0                         */

/* ---------------------------- variable loop ---------------------------- */
.Lvar:
        leaq    (%r12,%rbp,8), %rax    /* &Q(i-2,v)                     */
        vmovsd     (%rax), %xmm0       /* s0                            */
        vmovsd   56(%rax), %xmm1       /* s1                            */
        vmovsd  112(%rax), %xmm2       /* s2                            */
        vmovsd  168(%rax), %xmm3       /* s3                            */
        vmovsd  224(%rax), %xmm4       /* s4                            */

        /* ---------------- b1 = 13/12*t^2 + 1/4*u^2 ---------------- */
        vmulsd  .LC2(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5           /* t = s0-2s1+s2         */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  .LC4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LC3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6           /* u = s0-4s1+3s2        */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LCq(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8           /* b1                    */

        /* ---------------- b2 ---------------- */
        vmulsd  .LC2(%rip), %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5           /* t = s1-2s2+s3         */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6           /* u = s1-s3             */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LCq(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9           /* b2                    */

        /* ---------------- b3 ---------------- */
        vmulsd  .LC2(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5           /* t = s2-2s3+s4         */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  .LC3(%rip), %xmm2, %xmm6
        vmulsd  .LC4(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6           /* u = 3s2-4s3+s4        */
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LCq(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10          /* b3                    */

        /* tau = |b1 - b3| */
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  .LCabs(%rip), %xmm11, %xmm11  /* tau                   */

        /* b_k <- 1 + tau/(b_k + 1e-36) */
        vmovsd  .LCtiny(%rip), %xmm6
        vmovsd  .LC1(%rip),    %xmm7

        vaddsd  %xmm6, %xmm8,  %xmm8
        vdivsd  %xmm8, %xmm11, %xmm8
        vaddsd  %xmm7, %xmm8,  %xmm8          /* b1                    */

        vaddsd  %xmm6, %xmm9,  %xmm9
        vdivsd  %xmm9, %xmm11, %xmm9
        vaddsd  %xmm7, %xmm9,  %xmm9          /* b2                    */

        vaddsd  %xmm6, %xmm10, %xmm10
        vdivsd  %xmm10,%xmm11, %xmm10
        vaddsd  %xmm7, %xmm10, %xmm10         /* b3                    */

        /* =========================== up =========================== */
        vmulsd  .LC01(%rip), %xmm8,  %xmm5    /* a1 = 0.1*b1           */
        vmulsd  .LC06(%rip), %xmm9,  %xmm6    /* a2 = 0.6*b2           */
        vmulsd  .LC03(%rip), %xmm10, %xmm7    /* a3 = 0.3*b3           */
        vaddsd  %xmm6, %xmm5, %xmm11
        vaddsd  %xmm7, %xmm11, %xmm11         /* a1+a2+a3              */
        vmovsd  .LC1(%rip), %xmm12
        vdivsd  %xmm11, %xmm12, %xmm11        /* inv                   */

        /* term1 = inv*a1*( 2/6 s0 - 7/6 s1 + 11/6 s2 ) */
        vmulsd  .LC26(%rip),  %xmm0, %xmm12
        vmulsd  .LCm76(%rip), %xmm1, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  .LC116(%rip), %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm5, %xmm11, %xmm13         /* inv*a1                */
        vmulsd  %xmm12, %xmm13, %xmm12        /* term1                 */

        /* term2 = inv*a2*( -1/6 s1 + 5/6 s2 + 2/6 s3 ) */
        vmulsd  .LCm16(%rip), %xmm1, %xmm13
        vmulsd  .LC56(%rip),  %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  .LC26(%rip),  %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm6, %xmm11, %xmm14         /* inv*a2                */
        vmulsd  %xmm13, %xmm14, %xmm13        /* term2                 */
        vaddsd  %xmm13, %xmm12, %xmm12        /* term1+term2           */

        /* term3 = inv*a3*( 2/6 s2 + 5/6 s3 - 1/6 s4 ) */
        vmulsd  .LC26(%rip),  %xmm2, %xmm13
        vmulsd  .LC56(%rip),  %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  .LCm16(%rip), %xmm4, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm7, %xmm11, %xmm14         /* inv*a3                */
        vmulsd  %xmm13, %xmm14, %xmm13        /* term3                 */
        vaddsd  %xmm13, %xmm12, %xmm12        /* up (raw)              */

        /* up = f*up + (1-f)*s2 */
        vmovsd  0(%rsp), %xmm13
        vmulsd  %xmm13, %xmm12, %xmm12
        vmovsd  8(%rsp), %xmm13
        vmulsd  %xmm13, %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12        /* up -> xmm12           */

        /* =========================== um =========================== */
        vmulsd  .LC03(%rip), %xmm8,  %xmm5    /* a1 = 0.3*b1           */
        vmulsd  .LC06(%rip), %xmm9,  %xmm6    /* a2 = 0.6*b2           */
        vmulsd  .LC01(%rip), %xmm10, %xmm7    /* a3 = 0.1*b3           */
        vaddsd  %xmm6, %xmm5, %xmm11
        vaddsd  %xmm7, %xmm11, %xmm11
        vmovsd  .LC1(%rip), %xmm13
        vdivsd  %xmm11, %xmm13, %xmm11        /* inv                   */

        /* term1 = inv*a1*( -1/6 s0 + 5/6 s1 + 2/6 s2 ) */
        vmulsd  .LCm16(%rip), %xmm0, %xmm13
        vmulsd  .LC56(%rip),  %xmm1, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  .LC26(%rip),  %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm5, %xmm11, %xmm14
        vmulsd  %xmm13, %xmm14, %xmm13        /* term1                 */

        /* term2 = inv*a2*( 2/6 s1 + 5/6 s2 - 1/6 s3 ) */
        vmulsd  .LC26(%rip),  %xmm1, %xmm14
        vmulsd  .LC56(%rip),  %xmm2, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .LCm16(%rip), %xmm3, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm6, %xmm11, %xmm15
        vmulsd  %xmm14, %xmm15, %xmm14        /* term2                 */
        vaddsd  %xmm14, %xmm13, %xmm13

        /* term3 = inv*a3*( 11/6 s2 - 7/6 s3 + 2/6 s4 ) */
        vmulsd  .LC116(%rip), %xmm2, %xmm14
        vmulsd  .LCm76(%rip), %xmm3, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .LC26(%rip),  %xmm4, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm11, %xmm15
        vmulsd  %xmm14, %xmm15, %xmm14        /* term3                 */
        vaddsd  %xmm14, %xmm13, %xmm13        /* um (raw)              */

        /* um = f*um + (1-f)*s2 */
        vmovsd  0(%rsp), %xmm14
        vmulsd  %xmm14, %xmm13, %xmm13
        vmovsd  8(%rsp), %xmm14
        vmulsd  %xmm14, %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13        /* um -> xmm13           */

        /* ---------- monotonicity: if ((up-s2)*(s2-um) <= 0) up=um=s2 ---- */
        vsubsd  %xmm2,  %xmm12, %xmm5         /* up - s2               */
        vsubsd  %xmm13, %xmm2,  %xmm6         /* s2 - um               */
        vmulsd  %xmm6,  %xmm5,  %xmm5         /* product               */
        vxorpd  %xmm6,  %xmm6,  %xmm6
        /* mask = (product > 0) ? all-ones : 0   (NaN product -> 0 -> s2) */
        vcmpnlesd %xmm6, %xmm5, %xmm5
        vblendvpd %xmm5, %xmm12, %xmm2, %xmm12    /* up = mask?up:s2   */
        vblendvpd %xmm5, %xmm13, %xmm2, %xmm13    /* um = mask?um:s2   */

        /* ---------------- store qp / qm ---------------- */
        leaq    (%rbx,%r14), %rax
        vmovsd  %xmm12, (%rax,%rbp,8)         /* qp[7*i+v]             */
        leaq    (%r11,%r14), %rax
        vmovsd  %xmm13, (%rax,%rbp,8)         /* qm[7*i+v]             */

        incq    %rbp
        cmpq    $7, %rbp
        jb      .Lvar

        /* ---------------- floors on DENS(0) and PRES(4) ---------------- */
        leaq    (%rbx,%r14), %rax             /* &qp[7*i]              */
        leaq    (%r11,%r14), %rdx             /* &qm[7*i]              */
        vmovsd  16(%rsp), %xmm14              /* smalldens             */
        vmovsd  24(%rsp), %xmm15              /* smallpres             */

        vmovsd  0(%rax), %xmm0
        vmaxsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rax)

        vmovsd  32(%rax), %xmm0
        vmaxsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rax)

        vmovsd  0(%rdx), %xmm0
        vmaxsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdx)

        vmovsd  32(%rdx), %xmm0
        vmaxsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rdx)

        /* ---------------- advance to next cell ---------------- */
        addq    $56, %r12
        addq    $56, %r14
        incq    %r13
        cmpq    %r9, %r13
        jb      .Lcell

        addq    $40, %rsp
        .cfi_def_cfa_offset 56
        popq    %r15
        .cfi_def_cfa_offset 48
        popq    %r14
        .cfi_def_cfa_offset 40
        popq    %r13
        .cfi_def_cfa_offset 32
        popq    %r12
        .cfi_def_cfa_offset 24
        popq    %rbp
        .cfi_def_cfa_offset 16
        popq    %rbx
        .cfi_def_cfa_offset 8
.Ldone:
        vzeroupper
        ret
        .cfi_endproc
        .size   spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
