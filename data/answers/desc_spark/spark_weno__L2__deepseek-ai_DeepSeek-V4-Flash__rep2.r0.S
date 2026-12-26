/* spark_weno.S */
    .text
    .globl spark_weno

/* 
    Function signature:
    void spark_weno(long n, const double *q, const double *flat,
                    double smalldens, double smallpres,
                    double *qm, double *qp)
    System V AMD64: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
                    rcx=qm, r8=qp
*/

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* Save scalar constants */
    movsd   %xmm0, -8(%rbp)   /* smalldens */
    movsd   %xmm1, -16(%rbp)  /* smallpres */

    /* Load constants */
    movsd   .Lconst_1e36(%rip), %xmm13       /* eps = 1e-36 */
    movsd   .Lconst_third(%rip), %xmm14      /* 1/3 */
    movsd   .Lconst_five_sixth(%rip), %xmm15 /* 5/6 */
    movsd   .Lconst_eleven_sixth(%rip), %xmm12 /* 11/6 */
    movsd   .Lconst_seven_sixth(%rip), %xmm11  /* 7/6 */
    movsd   .Lconst_one_12(%rip), %xmm10     /* 13/12? careful */
    movsd   .Lconst_13_12(%rip), %xmm9       /* 13/12 */
    movsd   .Lconst_quarter(%rip), %xmm8     /* 1/4 */
    movsd   .Lconst_01(%rip), %xmm7          /* 0.1 */
    movsd   .Lconst_06(%rip), %xmm6          /* 0.6 */
    movsd   .Lconst_03(%rip), %xmm5          /* 0.3 */

    /* Loop over cells i = 0..n-1 */
    xorl    %ebx, %ebx                       /* i = 0 */
.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Lend_loop_i

    /* r9 = i  (need to keep) */
    movq    %rbx, %r9

    /* Load f = flat[i] */
    movsd   (%rdx,%rbx,8), %xmm4             /* f */

    /* We'll reconstruct each of 7 variables */
    xorl    %r14d, %r14d                     /* v = 0 */
.Lvar_loop:
    cmpl    $7, %r14d
    jge     .Lend_var_loop

    /* Compute indices for q values for cell i, variable v */
    /* base = i+2 (guard offset) */
    movq    %r9, %r10
    addq    $2, %r10                         /* i+2 */
    imulq   $7, %r10, %r10
    addq    %r14, %r10                       /* q_index for cell i */
    leaq    (%rsi,%r10,8), %r11              /* ptr to q[i+2][v] */

    /* Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    movsd   -14*8(%r11), %xmm0               /* q[i-2] */
    movsd   -7*8(%r11), %xmm1                /* q[i-1] */
    movsd   0(%r11), %xmm2                   /* q[i]   */
    movsd   7*8(%r11), %xmm3                 /* q[i+1] */
    movsd   14*8(%r11), %xmm4tmp             /* q[i+2] — but we're using xmm4 for f */
    /* we'll move to another register */
    movsd   14*8(%r11), %xmm16               /* q[i+2] */

    /* Compute right face candidates P1,P2,P3 */
    /* P1 = (1/3) q[i-2] - (7/6) q[i-1] + (11/6) q[i] */
    mulsd   %xmm14, %xmm0
    mulsd   %xmm11, %xmm1
    mulsd   %xmm12, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -32(%rbp)                 /* P1 */

    /* P2 = -(1/6) q[i-1] + (5/6) q[i] + (1/3) q[i+1] */
    movsd   -7*8(%r11), %xmm0                /* q[i-1] */
    movsd   0(%r11), %xmm1                   /* q[i] */
    movsd   7*8(%r11), %xmm2                 /* q[i+1] */
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm0
    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -24(%rbp)                 /* P2 */

    /* P3 = (1/3) q[i] + (5/6) q[i+1] - (1/6) q[i+2] */
    movsd   0(%r11), %xmm0
    movsd   7*8(%r11), %xmm1
    movsd   14*8(%r11), %xmm2
    mulsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm1
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -16(%rbp)                 /* P3 */

    /* Compute left face candidates M1,M2,M3 */
    /* M1 = -(1/6) q[i-2] + (5/6) q[i-1] + (1/3) q[i] */
    movsd   -14*8(%r11), %xmm0
    movsd   -7*8(%r11), %xmm1
    movsd   0(%r11), %xmm2
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm0
    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -48(%rbp)                 /* M1 */

    /* M2 = (1/3) q[i-1] + (5/6) q[i] - (1/6) q[i+1] */
    movsd   -7*8(%r11), %xmm0
    movsd   0(%r11), %xmm1
    movsd   7*8(%r11), %xmm2
    mulsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm1
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -40(%rbp)                 /* M2 */

    /* M3 = (11/6) q[i] - (7/6) q[i+1] + (1/3) q[i+2] */
    movsd   0(%r11), %xmm0
    movsd   7*8(%r11), %xmm1
    movsd   14*8(%r11), %xmm2
    mulsd   %xmm12, %xmm0
    mulsd   %xmm11, %xmm1
    mulsd   %xmm14, %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -56(%rbp)                 /* M3 */

    /* Compute beta1, beta2, beta3 */
    /* beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2 */
    movsd   -14*8(%r11), %xmm0
    movsd   -7*8(%r11), %xmm1
    movsd   0(%r11), %xmm2
    /* temp1 = q[i-2] - 2*q[i-1] + q[i] */
    movapd  %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3                     /* q0-2q1+q2 */
    mulsd   %xmm3, %xmm3                     /* square */
    mulsd   %xmm9, %xmm3                     /* *13/12 */
    /* temp2 = q[i-2] - 4*q[i-1] + 3*q[i] */
    movapd  %xmm0, %xmm4
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5                     /* 4*q1 */
    subsd   %xmm5, %xmm4
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm2, %xmm5                     /* 3*q2 */
    addsd   %xmm5, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -64(%rbp)                 /* beta1 */

    /* beta2 = 13/12*(q[i-1]-2q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2 */
    movsd   -7*8(%r11), %xmm0
    movsd   0(%r11), %xmm1
    movsd   7*8(%r11), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm9, %xmm3
    movapd  %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -72(%rbp)                 /* beta2 */

    /* beta3 = 13/12*(q[i]-2q[i+1]+q[i+2])^2 + 1/4*(3q[i]-4q[i+1]+q[i+2])^2 */
    movsd   0(%r11), %xmm0
    movsd   7*8(%r11), %xmm1
    movsd   14*8(%r11), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3
    subsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm9, %xmm3
    movapd  %xmm0, %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm0, %xmm4                     /* 3*q[i] */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5                     /* 4*q[i+1] */
    subsd   %xmm5, %xmm4
    addsd   %xmm2, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, -80(%rbp)                 /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd   -64(%rbp), %xmm0
    subsd   -80(%rbp), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0
    movsd   %xmm0, -88(%rbp)                 /* tau5 */

    /* Compute alpha+_k and alpha-_k */
    /* alpha+_1 = 0.1 * (1 + tau5/(beta1+eps)) */
    movsd   -64(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   %xmm1, -96(%rbp)                 /* alpha+_1 */

    /* alpha+_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -72(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, -104(%rbp)                /* alpha+_2 */

    /* alpha+_3 = 0.3 * (1 + tau5/(beta3+eps)) */
    movsd   -80(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, -112(%rbp)                /* alpha+_3 */

    /* alpha-_1 = 0.3 * (1 + tau5/(beta1+eps)) */
    movsd   -64(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   %xmm1, -120(%rbp)                /* alpha-_1 */

    /* alpha-_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -72(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   %xmm1, -128(%rbp)                /* alpha-_2 */

    /* alpha-_3 = 0.1 * (1 + tau5/(beta3+eps)) */
    movsd   -80(%rbp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lconst_one(%rip), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   %xmm1, -136(%rbp)                /* alpha-_3 */

    /* Sum alpha+ and alpha- */
    movsd   -96(%rbp), %xmm0
    addsd   -104(%rbp), %xmm0
    addsd   -112(%rbp), %xmm0
    movsd   %xmm0, -144(%rbp)                /* sum_ap */

    movsd   -120(%rbp), %xmm0
    addsd   -128(%rbp), %xmm0
    addsd   -136(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)                /* sum_am */

    /* Compute u+ = f * (omega+_1*P1 + omega+_2*P2 + omega+_3*P3) + (1-f)*q_i */
    movsd   -96(%rbp), %xmm0
    divsd   -144(%rbp), %xmm0
    mulsd   -32(%rbp), %xmm0                 /* omega+_1*P1 */
    movsd   -104(%rbp), %xmm1
    divsd   -144(%rbp), %xmm1
    mulsd   -24(%rbp), %xmm1                 /* omega+_2*P2 */
    addsd   %xmm1, %xmm0
    movsd   -112(%rbp), %xmm1
    divsd   -144(%rbp), %xmm1
    mulsd   -16(%rbp), %xmm1                 /* omega+_3*P3 */
    addsd   %xmm1, %xmm0

    movsd   0(%r11), %xmm1                   /* q_i */
    movapd  %xmm0, %xmm2
    mulsd   %xmm4, %xmm2                     /* f*sum+ */
    movapd  .Lconst_one(%rip), %xmm3
    subsd   %xmm4, %xmm3                     /* 1-f */
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -160(%rbp)                /* u+ */

    /* Compute u- = f * (omega-_1*M1 + omega-_2*M2 + omega-_3*M3) + (1-f)*q_i */
    movsd   -120(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    mulsd   -48(%rbp), %xmm0                 /* omega-_1*M1 */
    movsd   -128(%rbp), %xmm1
    divsd   -152(%rbp), %xmm1
    mulsd   -40(%rbp), %xmm1                 /* omega-_2*M2 */
    addsd   %xmm1, %xmm0
    movsd   -136(%rbp), %xmm1
    divsd   -152(%rbp), %xmm1
    mulsd   -56(%rbp), %xmm1                 /* omega-_3*M3 */
    addsd   %xmm1, %xmm0

    movsd   0(%r11), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm4, %xmm2
    movapd  .Lconst_one(%rip), %xmm3
    subsd   %xmm4, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -168(%rbp)                /* u- */

    /* Check (u+ - q_i)*(q_i - u-) <= 0? If so set both to q_i */
    movsd   -160(%rbp), %xmm0
    subsd   %xmm1, %xmm0                     /* u+ - q_i */
    movsd   %xmm1, %xmm2
    subsd   -168(%rbp), %xmm2                /* q_i - u- */
    mulsd   %xmm0, %xmm2
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    ja      .Lno_clamp
    /* clamp to q_i */
    movsd   %xmm1, -160(%rbp)
    movsd   %xmm1, -168(%rbp)
.Lno_clamp:

    /* Store to qp and qm */
    /* qp index = 7*i + v */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r14, %rax
    leaq    (%r8,%rax,8), %rax               /* qp ptr */
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, (%rax)

    leaq    (%rcx,%rax,8), %rcx_tmp?? — careful, rcx already used, keep r15 as qm base */
    /* better: use r15 for qm */
    movq    %rcx, %r15                        /* save qm base */

    leaq    (%r15,%rax,8), %rax               /* qm ptr */
    movsd   -168(%rbp), %xmm0
    movsd   %xmm0, (%rax)

    /* next variable */
    incl    %r14d
    jmp     .Lvar_loop
.Lend_var_loop:

    /* Apply floor to rho (v=0) and p (v=4) for this cell */
    /* rho floor in qm */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    leaq    (%r15,%rax,8), %r10              /* qm base for cell i */
    movsd   (%r10), %xmm0
    movsd   -8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    /* rho floor in qp */
    leaq    (%r8,%rax,8), %r11
    movsd   (%r11), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)

    /* p floor: v=4 => offset 4*8 */
    movsd   4*8(%r10), %xmm0
    movsd   -16(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 4*8(%r10)

    movsd   4*8(%r11), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 4*8(%r11)

    /* next i */
    incq    %rbx
    jmp     .Lloop_i
.Lend_loop_i:

    /* Epilogue */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Lconst_1e36:
    .double 1e-36
.Lconst_third:
    .double 0.33333333333333333333
.Lconst_five_sixth:
    .double 0.83333333333333333333
.Lconst_eleven_sixth:
    .double 1.83333333333333333333
.Lconst_seven_sixth:
    .double 1.16666666666666666667
.Lconst_one_12:
    .double 0.08333333333333333333
.Lconst_13_12:
    .double 1.08333333333333333333
.Lconst_quarter:
    .double 0.25
.Lconst_neg_one_sixth:
    .double -0.16666666666666666667
.Lconst_01:
    .double 0.1
.Lconst_06:
    .double 0.6
.Lconst_03:
    .double 0.3
.Lconst_one:
    .double 1.0
.L_abs_mask:
    .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
