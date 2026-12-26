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
    subq    $208, %rsp

    /* Save scalar constants */
    movsd   %xmm0, -8(%rbp)   /* smalldens */
    movsd   %xmm1, -16(%rbp)  /* smallpres */

    /* Load constants into regular registers for later use */
    movsd   .Lconst_1e36(%rip), %xmm13       /* eps = 1e-36 */
    movsd   .Lconst_third(%rip), %xmm12      /* 1/3 */
    movsd   .Lconst_five_sixth(%rip), %xmm11 /* 5/6 */
    movsd   .Lconst_eleven_sixth(%rip), %xmm10 /* 11/6 */
    movsd   .Lconst_seven_sixth(%rip), %xmm9  /* 7/6 */
    movsd   .Lconst_13_12(%rip), %xmm8       /* 13/12 */
    movsd   .Lconst_quarter(%rip), %xmm7     /* 1/4 */
    movsd   .Lconst_neg_one_sixth(%rip), %xmm6 /* -1/6 */
    movsd   .Lconst_01(%rip), %xmm5          /* 0.1 */
    movsd   .Lconst_06(%rip), %xmm4          /* 0.6 */
    movsd   .Lconst_03(%rip), %xmm3          /* 0.3 */
    movsd   .Lconst_one(%rip), %xmm2         /* 1.0 */

    /* Loop over cells i = 0..n-1 */
    xorl    %ebx, %ebx                       /* i = 0 */
.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Lend_loop_i

    /* r9 = i */
    movq    %rbx, %r9

    /* Load f = flat[i] */
    movsd   (%rdx,%rbx,8), %xmm0             /* f */
    movsd   %xmm0, -184(%rbp)                /* save f */

    /* We'll reconstruct each of 7 variables */
    xorl    %r14d, %r14d                     /* v = 0 */
.Lvar_loop:
    cmpl    $7, %r14d
    jge     .Lend_var_loop

    /* Compute pointer to q[i+2][v] */
    movq    %r9, %r10
    addq    $2, %r10                         /* i+2 */
    imulq   $7, %r10, %r10
    addq    %r14, %r10                       /* q_index for cell i */
    leaq    (%rsi,%r10,8), %r11              /* ptr to q[i+2][v] */

    /* Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} into xmm registers */
    movsd   -14*8(%r11), %xmm1               /* q[i-2] */
    movsd   -7*8(%r11), %xmm11               /* q[i-1] */
    movsd   0(%r11), %xmm12                  /* q[i]   */
    movsd   7*8(%r11), %xmm13                /* q[i+1] */
    movsd   14*8(%r11), %xmm14               /* q[i+2] */

    /* Save these for later use */
    movsd   %xmm1, -192(%rbp)                /* q[i-2] */
    movsd   %xmm11, -200(%rbp)               /* q[i-1] */
    movsd   %xmm12, -208(%rbp)               /* q[i]   */

    /* Compute right face candidates P1,P2,P3 */
    /* P1 = (1/3) q[i-2] - (7/6) q[i-1] + (11/6) q[i] */
    movsd   -192(%rbp), %xmm15
    mulsd   .Lconst_third(%rip), %xmm15
    movsd   -200(%rbp), %xmm0
    mulsd   .Lconst_seven_sixth(%rip), %xmm0
    subsd   %xmm0, %xmm15
    movsd   -208(%rbp), %xmm0
    mulsd   .Lconst_eleven_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -24(%rbp)                /* P1 */

    /* P2 = -(1/6) q[i-1] + (5/6) q[i] + (1/3) q[i+1] */
    movsd   -200(%rbp), %xmm15
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm15
    movsd   -208(%rbp), %xmm0
    mulsd   .Lconst_five_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   7*8(%r11), %xmm0
    mulsd   .Lconst_third(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -32(%rbp)                /* P2 */

    /* P3 = (1/3) q[i] + (5/6) q[i+1] - (1/6) q[i+2] */
    movsd   -208(%rbp), %xmm15
    mulsd   .Lconst_third(%rip), %xmm15
    movsd   7*8(%r11), %xmm0
    mulsd   .Lconst_five_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   14*8(%r11), %xmm0
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -40(%rbp)                /* P3 */

    /* Compute left face candidates M1,M2,M3 */
    /* M1 = -(1/6) q[i-2] + (5/6) q[i-1] + (1/3) q[i] */
    movsd   -192(%rbp), %xmm15
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm15
    movsd   -200(%rbp), %xmm0
    mulsd   .Lconst_five_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   -208(%rbp), %xmm0
    mulsd   .Lconst_third(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -48(%rbp)                /* M1 */

    /* M2 = (1/3) q[i-1] + (5/6) q[i] - (1/6) q[i+1] */
    movsd   -200(%rbp), %xmm15
    mulsd   .Lconst_third(%rip), %xmm15
    movsd   -208(%rbp), %xmm0
    mulsd   .Lconst_five_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   7*8(%r11), %xmm0
    mulsd   .Lconst_neg_one_sixth(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -56(%rbp)                /* M2 */

    /* M3 = (11/6) q[i] - (7/6) q[i+1] + (1/3) q[i+2] */
    movsd   -208(%rbp), %xmm15
    mulsd   .Lconst_eleven_sixth(%rip), %xmm15
    movsd   7*8(%r11), %xmm0
    mulsd   .Lconst_seven_sixth(%rip), %xmm0
    subsd   %xmm0, %xmm15
    movsd   14*8(%r11), %xmm0
    mulsd   .Lconst_third(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -64(%rbp)                /* M3 */

    /* Compute beta1, beta2, beta3 */
    /* beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2 */
    /* term1 = q[i-2] - 2*q[i-1] + q[i] */
    movsd   -192(%rbp), %xmm15
    movsd   -200(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm15
    addsd   -208(%rbp), %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   .Lconst_13_12(%rip), %xmm15

    /* term2 = q[i-2] - 4*q[i-1] + 3*q[i] */
    movsd   -192(%rbp), %xmm0
    movsd   -200(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -208(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   -208(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lconst_quarter(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -72(%rbp)                /* beta1 */

    /* beta2 = 13/12*(q[i-1]-2q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2 */
    movsd   -200(%rbp), %xmm15
    movsd   -208(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm15
    movsd   7*8(%r11), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   .Lconst_13_12(%rip), %xmm15
    movsd   -200(%rbp), %xmm0
    movsd   7*8(%r11), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lconst_quarter(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -80(%rbp)                /* beta2 */

    /* beta3 = 13/12*(q[i]-2q[i+1]+q[i+2])^2 + 1/4*(3q[i]-4q[i+1]+q[i+2])^2 */
    movsd   -208(%rbp), %xmm15
    movsd   7*8(%r11), %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm15
    movsd   14*8(%r11), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   .Lconst_13_12(%rip), %xmm15
    movsd   -208(%rbp), %xmm0
    addsd   %xmm0, %xmm0
    addsd   -208(%rbp), %xmm0
    movsd   7*8(%r11), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   14*8(%r11), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lconst_quarter(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -88(%rbp)                /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd   -72(%rbp), %xmm15
    subsd   -88(%rbp), %xmm15
    andpd   .L_abs_mask(%rip), %xmm15
    movsd   %xmm15, -96(%rbp)                /* tau5 */

    /* Compute alpha+_k and alpha-_k */
    /* alpha+_1 = 0.1 * (1 + tau5/(beta1+eps)) */
    movsd   -72(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_01(%rip), %xmm0
    movsd   %xmm0, -104(%rbp)                /* alpha+_1 */

    /* alpha+_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -80(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_06(%rip), %xmm0
    movsd   %xmm0, -112(%rbp)                /* alpha+_2 */

    /* alpha+_3 = 0.3 * (1 + tau5/(beta3+eps)) */
    movsd   -88(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_03(%rip), %xmm0
    movsd   %xmm0, -120(%rbp)                /* alpha+_3 */

    /* alpha-_1 = 0.3 * (1 + tau5/(beta1+eps)) */
    movsd   -72(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_03(%rip), %xmm0
    movsd   %xmm0, -128(%rbp)                /* alpha-_1 */

    /* alpha-_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -80(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_06(%rip), %xmm0
    movsd   %xmm0, -136(%rbp)                /* alpha-_2 */

    /* alpha-_3 = 0.1 * (1 + tau5/(beta3+eps)) */
    movsd   -88(%rbp), %xmm15
    addsd   .Lconst_1e36(%rip), %xmm15
    movsd   -96(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    addsd   .Lconst_one(%rip), %xmm0
    mulsd   .Lconst_01(%rip), %xmm0
    movsd   %xmm0, -144(%rbp)                /* alpha-_3 */

    /* Sum alpha+ and alpha- */
    movsd   -104(%rbp), %xmm15
    addsd   -112(%rbp), %xmm15
    addsd   -120(%rbp), %xmm15
    movsd   %xmm15, -152(%rbp)               /* sum_ap */

    movsd   -128(%rbp), %xmm15
    addsd   -136(%rbp), %xmm15
    addsd   -144(%rbp), %xmm15
    movsd   %xmm15, -160(%rbp)               /* sum_am */

    /* Load f */
    movsd   -184(%rbp), %xmm1                /* f */

    /* Compute u+ = f * (omega+_1*P1 + omega+_2*P2 + omega+_3*P3) + (1-f)*q_i */
    movsd   -104(%rbp), %xmm15
    divsd   -152(%rbp), %xmm15
    mulsd   -24(%rbp), %xmm15
    movsd   -112(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    mulsd   -32(%rbp), %xmm0
    addsd   %xmm0, %xmm15
    movsd   -120(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    mulsd   -40(%rbp), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15                    /* f * sum_omega_P */
    movsd   .Lconst_one(%rip), %xmm0
    subsd   %xmm1, %xmm0                     /* 1-f */
    mulsd   -208(%rbp), %xmm0                /* (1-f)*q_i */
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -168(%rbp)               /* u+ */

    /* Compute u- = f * (omega-_1*M1 + omega-_2*M2 + omega-_3*M3) + (1-f)*q_i */
    movsd   -128(%rbp), %xmm15
    divsd   -160(%rbp), %xmm15
    mulsd   -48(%rbp), %xmm15
    movsd   -136(%rbp), %xmm0
    divsd   -160(%rbp), %xmm0
    mulsd   -56(%rbp), %xmm0
    addsd   %xmm0, %xmm15
    movsd   -144(%rbp), %xmm0
    divsd   -160(%rbp), %xmm0
    mulsd   -64(%rbp), %xmm0
    addsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15                    /* f * sum_omega_M */
    movsd   .Lconst_one(%rip), %xmm0
    subsd   %xmm1, %xmm0                     /* 1-f */
    mulsd   -208(%rbp), %xmm0                /* (1-f)*q_i */
    addsd   %xmm0, %xmm15
    movsd   %xmm15, -176(%rbp)               /* u- */

    /* Check (u+ - q_i)*(q_i - u-) <= 0? If so set both to q_i */
    movsd   -168(%rbp), %xmm15
    subsd   -208(%rbp), %xmm15               /* u+ - q_i */
    movsd   -208(%rbp), %xmm0
    subsd   -176(%rbp), %xmm0                /* q_i - u- */
    mulsd   %xmm15, %xmm0
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm0
    ja      .Lno_clamp
    movsd   -208(%rbp), %xmm15
    movsd   %xmm15, -168(%rbp)
    movsd   %xmm15, -176(%rbp)
.Lno_clamp:

    /* Store to qp and qm */
    /* qp index = 7*i + v */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r14, %rax
    leaq    (%r8,%rax,8), %r10               /* qp ptr */
    movsd   -168(%rbp), %xmm15
    movsd   %xmm15, (%r10)

    leaq    (%rcx,%rax,8), %r10              /* qm ptr */
    movsd   -176(%rbp), %xmm15
    movsd   %xmm15, (%r10)

    /* next variable */
    incl    %r14d
    jmp     .Lvar_loop
.Lend_var_loop:

    /* Apply floor to rho (v=0) and p (v=4) for this cell */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    leaq    (%rcx,%rax,8), %r10              /* qm base for cell i */
    leaq    (%r8,%rax,8), %r11               /* qp base for cell i */

    /* rho floor in qm */
    movsd   (%r10), %xmm15
    movsd   -8(%rbp), %xmm0
    maxsd   %xmm0, %xmm15
    movsd   %xmm15, (%r10)

    /* rho floor in qp */
    movsd   (%r11), %xmm15
    maxsd   %xmm0, %xmm15
    movsd   %xmm15, (%r11)

    /* p floor: v=4 => offset 4*8 */
    movsd   4*8(%r10), %xmm15
    movsd   -16(%rbp), %xmm0
    maxsd   %xmm0, %xmm15
    movsd   %xmm15, 4*8(%r10)

    movsd   4*8(%r11), %xmm15
    maxsd   %xmm0, %xmm15
    movsd   %xmm15, 4*8(%r11)

    /* next i */
    incq    %rbx
    jmp     .Lloop_i
.Lend_loop_i:

    /* Epilogue */
    addq    $208, %rsp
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
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
