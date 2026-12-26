/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * WENO-Z reconstruction of the 7 primitive variables over the n interior
 * cells 0 .. n-1.
 *
 * q holds n+4 cells (-2 .. n+1), 7 doubles per cell, value v of cell i is
 * q[7*(i+2)+v].  qm/qp hold 7*n doubles, qm[7*i+v] / qp[7*i+v] is the
 * reconstructed value of variable v of cell i at its left / right face.
 *
 * x86-64 System V, SSE2 only, no calls.
 */

        .section .rodata
        .p2align 4
C_sign:         .quad   0x7fffffffffffffff          /* abs() mask */
                .quad   0x7fffffffffffffff
C_one:          .double 1.0
C_three:        .double 3.0
C_five:         .double 5.0
C_seven:        .double 7.0
C_eleven:       .double 11.0
C_1_6:          .double 0.166666666666666666
C_13_12:        .double 1.083333333333333333
C_quarter:      .double 0.25
C_g1:           .double 0.1
C_g2:           .double 0.6
C_g3:           .double 0.3
C_eps:          .double 1e-36

        .text
        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp                 /* P1 P2 P3 M1 M2 M3 scratch */

        testq   %rdi, %rdi
        jle     .Lreturn

        movq    %rdi, %r13                /* n */
        movq    %rsi, %rbx                /* q + 56*i  (cell i-2 start) */
        movq    %rdx, %r12                /* flat */
        movq    %rcx, %r14                /* qm   (cell i base) */
        movq    %r8,  %r15                /* qp   (cell i base) */
        movsd   %xmm0, %xmm14             /* smalldens */
        movsd   %xmm1, %xmm15             /* smallpres */

        .p2align 4
.Lcell:
        movsd   (%r12), %xmm12            /* f = flat[i] */

        movq    %rbx, %rax                /* &q[7*i     + v] = &q_{i-2}[v] */
        movq    %r14, %r9                 /* &qm[7*i    + v] */
        movq    %r15, %r10                /* &qp[7*i    + v] */
        movl    $7, %r11d

        .p2align 4
.Lvar:
        /* ---- a=q_{i-2}, b=q_{i-1}, c=q_i, d=q_{i+1}, e=q_{i+2} ---- */
        movsd   0(%rax),   %xmm0
        movsd   56(%rax),  %xmm1
        movsd   112(%rax), %xmm2
        movsd   168(%rax), %xmm3
        movsd   224(%rax), %xmm4

        /* ---- P1 = (2a - 7b + 11c)/6 ---- */
        movapd  %xmm0, %xmm5
        addsd   %xmm5, %xmm5                 /* 2a */
        movapd  %xmm1, %xmm6
        mulsd   C_seven(%rip), %xmm6         /* 7b */
        subsd   %xmm6, %xmm5                 /* 2a - 7b */
        movapd  %xmm2, %xmm6
        mulsd   C_eleven(%rip), %xmm6        /* 11c */
        addsd   %xmm6, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 0(%rsp)

        /* ---- P2 = (-b + 5c + 2d)/6 ---- */
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5                 /* 2d */
        movapd  %xmm2, %xmm6
        mulsd   C_five(%rip), %xmm6          /* 5c */
        addsd   %xmm6, %xmm5
        subsd   %xmm1, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 8(%rsp)

        /* ---- P3 = (2c + 5d - e)/6 ---- */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5                 /* 2c */
        movapd  %xmm3, %xmm6
        mulsd   C_five(%rip), %xmm6          /* 5d */
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 16(%rsp)

        /* ---- M1 = (-a + 5b + 2c)/6 ---- */
        movapd  %xmm1, %xmm5
        mulsd   C_five(%rip), %xmm5          /* 5b */
        movapd  %xmm2, %xmm6
        addsd   %xmm6, %xmm6                 /* 2c */
        addsd   %xmm6, %xmm5
        subsd   %xmm0, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 24(%rsp)

        /* ---- M2 = (2b + 5c - d)/6 ---- */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5                 /* 2b */
        movapd  %xmm2, %xmm6
        mulsd   C_five(%rip), %xmm6          /* 5c */
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 32(%rsp)

        /* ---- M3 = (11c - 7d + 2e)/6 ---- */
        movapd  %xmm2, %xmm5
        mulsd   C_eleven(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   C_seven(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm6, %xmm6                 /* 2e */
        addsd   %xmm6, %xmm5
        mulsd   C_1_6(%rip), %xmm5
        movsd   %xmm5, 40(%rsp)

        /* ---- beta1 = 13/12 s^2 + 1/4 t^2, s=a-2b+c, t=a-4b+3c ---- */
        movapd  %xmm1, %xmm5
        addsd   %xmm5, %xmm5                 /* 2b */
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6                 /* s */
        addsd   %xmm5, %xmm5                 /* 4b */
        movapd  %xmm0, %xmm8
        subsd   %xmm5, %xmm8
        movapd  %xmm2, %xmm7
        mulsd   C_three(%rip), %xmm7         /* 3c */
        addsd   %xmm7, %xmm8                 /* t */
        mulsd   %xmm6, %xmm6
        mulsd   C_13_12(%rip), %xmm6
        mulsd   %xmm8, %xmm8
        mulsd   C_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm6                 /* beta1 */

        /* ---- beta2 = 13/12 u^2 + 1/4 v^2, u=b-2c+d, v=b-d ---- */
        movapd  %xmm2, %xmm5
        addsd   %xmm5, %xmm5                 /* 2c */
        movapd  %xmm1, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm3, %xmm7                 /* u */
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8                 /* v */
        mulsd   %xmm7, %xmm7
        mulsd   C_13_12(%rip), %xmm7
        mulsd   %xmm8, %xmm8
        mulsd   C_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm7                 /* beta2 */

        /* ---- beta3 = 13/12 w^2 + 1/4 x^2, w=c-2d+e, x=3c-4d+e ---- */
        movapd  %xmm3, %xmm5
        addsd   %xmm5, %xmm5                 /* 2d */
        movapd  %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8                 /* w */
        addsd   %xmm5, %xmm5                 /* 4d */
        movapd  %xmm2, %xmm9
        mulsd   C_three(%rip), %xmm9         /* 3c */
        subsd   %xmm5, %xmm9
        addsd   %xmm4, %xmm9                 /* x */
        mulsd   %xmm8, %xmm8
        mulsd   C_13_12(%rip), %xmm8
        mulsd   %xmm9, %xmm9
        mulsd   C_quarter(%rip), %xmm9
        addsd   %xmm9, %xmm8                 /* beta3 */

        /* ---- tau5 = |beta1 - beta3| ---- */
        movapd  %xmm6, %xmm5
        subsd   %xmm8, %xmm5
        andpd   C_sign(%rip), %xmm5          /* tau5 */

        /* ---- d_k = 1 + tau5/(beta_k + eps) ---- */
        movapd  %xmm6, %xmm13
        addsd   C_eps(%rip), %xmm13
        movapd  %xmm5, %xmm9
        divsd   %xmm13, %xmm9
        addsd   C_one(%rip), %xmm9           /* d1 */

        movapd  %xmm7, %xmm13
        addsd   C_eps(%rip), %xmm13
        movapd  %xmm5, %xmm10
        divsd   %xmm13, %xmm10
        addsd   C_one(%rip), %xmm10          /* d2 */

        movapd  %xmm8, %xmm13
        addsd   C_eps(%rip), %xmm13
        movapd  %xmm5, %xmm11
        divsd   %xmm13, %xmm11
        addsd   C_one(%rip), %xmm11          /* d3 */

        /* ---- sum + = .1 d1 + .6 d2 + .3 d3 ; sum - = .3 d1 + .6 d2 + .1 d3 ---- */
        movapd  %xmm9, %xmm5
        mulsd   C_g1(%rip), %xmm5
        movapd  %xmm10, %xmm6
        mulsd   C_g2(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm11, %xmm7
        mulsd   C_g3(%rip), %xmm7
        addsd   %xmm7, %xmm5                 /* sum_p */

        movapd  %xmm9, %xmm6
        mulsd   C_g3(%rip), %xmm6
        movapd  %xmm10, %xmm7
        mulsd   C_g2(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm11, %xmm8
        mulsd   C_g1(%rip), %xmm8
        addsd   %xmm8, %xmm6                 /* sum_m */

        movsd   C_one(%rip), %xmm7
        divsd   %xmm5, %xmm7                 /* inv_p = 1/sum_p */
        movsd   C_one(%rip), %xmm8
        divsd   %xmm6, %xmm8                 /* inv_m = 1/sum_m */

        /* ---- raw_p = sum_k g+_k d_k P_k ---- */
        movsd   0(%rsp), %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   C_g1(%rip), %xmm13
        movapd  %xmm13, %xmm5

        movsd   8(%rsp), %xmm13
        mulsd   %xmm10, %xmm13
        mulsd   C_g2(%rip), %xmm13
        addsd   %xmm13, %xmm5

        movsd   16(%rsp), %xmm13
        mulsd   %xmm11, %xmm13
        mulsd   C_g3(%rip), %xmm13
        addsd   %xmm13, %xmm5                /* raw_p */

        /* ---- raw_m = sum_k g-_k d_k M_k ---- */
        movsd   24(%rsp), %xmm13
        mulsd   %xmm9, %xmm13
        mulsd   C_g3(%rip), %xmm13
        movapd  %xmm13, %xmm6

        movsd   32(%rsp), %xmm13
        mulsd   %xmm10, %xmm13
        mulsd   C_g2(%rip), %xmm13
        addsd   %xmm13, %xmm6

        movsd   40(%rsp), %xmm13
        mulsd   %xmm11, %xmm13
        mulsd   C_g1(%rip), %xmm13
        addsd   %xmm13, %xmm6                /* raw_m */

        /* ---- u+ = f * (raw_p*inv_p) + (1-f)*c ; u- = f * (raw_m*inv_m) + (1-f)*c ---- */
        mulsd   %xmm7, %xmm5                  /* sum w+_k P_k */
        mulsd   %xmm8, %xmm6                  /* sum w-_k M_k */

        movsd   C_one(%rip), %xmm9
        subsd   %xmm12, %xmm9                 /* 1 - f */
        mulsd   %xmm2, %xmm9                  /* (1-f)*c */

        movapd  %xmm5, %xmm10
        mulsd   %xmm12, %xmm10                /* f * (sum w+ P) */
        addsd   %xmm9, %xmm10                 /* u+ */

        movapd  %xmm6, %xmm11
        mulsd   %xmm12, %xmm11
        addsd   %xmm9, %xmm11                 /* u- */

        /* ---- if ((u+ - c)*(c - u-) <= 0) u+ = u- = c ---- */
        movapd  %xmm10, %xmm13
        subsd   %xmm2, %xmm13                 /* u+ - c */
        movapd  %xmm2, %xmm5
        subsd   %xmm11, %xmm5                 /* c - u- */
        mulsd   %xmm5, %xmm13                 /* prod */
        xorpd   %xmm6, %xmm6
        comisd  %xmm6, %xmm13                 /* prod ? 0 */
        ja      .Lkeep
        movapd  %xmm2, %xmm10
        movapd  %xmm2, %xmm11
.Lkeep:

        /* ---- store ---- */
        movsd   %xmm11, (%r9)                 /* qm[7*i+v] */
        movsd   %xmm10, (%r10)                /* qp[7*i+v] */

        addq    $8, %rax
        addq    $8, %r9
        addq    $8, %r10
        decl    %r11d
        jnz     .Lvar

        /* ---- clamp density (v=0) and pressure (v=4) ---- */
        movsd   (%r14), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%r14)

        movsd   32(%r14), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%r14)

        movsd   (%r15), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%r15)

        movsd   32(%r15), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%r15)

        /* ---- next cell ---- */
        addq    $56, %rbx
        addq    $8, %r12
        addq    $56, %r14
        addq    $56, %r15
        decq    %r13
        jnz     .Lcell

.Lreturn:
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spark_weno, .-spark_weno
