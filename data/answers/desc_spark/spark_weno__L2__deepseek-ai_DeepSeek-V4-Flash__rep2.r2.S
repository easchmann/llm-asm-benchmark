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
    subq    $200, %rsp

    /* Save scalar constants */
    movsd   %xmm0, -8(%rbp)   /* smalldens */
    movsd   %xmm1, -16(%rbp)  /* smallpres */

    /* Load constants */
    movsd   .Lconst_1e36(%rip), %xmm13       /* eps = 1e-36 */
    movsd   .Lconst_third(%rip), %xmm14      /* 1/3 */
    movsd   .Lconst_five_sixth(%rip), %xmm15 /* 5/6 */
    movsd   .Lconst_eleven_sixth(%rip), %xmm12 /* 11/6 */
    movsd   .Lconst_seven_sixth(%rip), %xmm11  /* 7/6 */
    movsd   .Lconst_13_12(%rip), %xmm9       /* 13/12 */
    movsd   .Lconst_quarter(%rip), %xmm8     /* 1/4 */
    movsd   .Lconst_neg_one_sixth(%rip), %xmm10 /* -1/6 */
    movsd   .Lconst_01(%rip), %xmm7          /* 0.1 */
    movsd   .Lconst_06(%rip), %xmm6          /* 0.6 */
    movsd   .Lconst_03(%rip), %xmm5          /* 0.3 */
    movsd   .Lconst_one(%rip), %xmm4         /* 1.0 */

    /* Loop over cells i = 0..n-1 */
    xorl    %ebx, %ebx                       /* i = 0 */
.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Lend_loop_i

    /* r9 = i */
    movq    %rbx, %r9

    /* Load f = flat[i] */
    movsd   (%rdx,%rbx,8), %xmm3             /* f */

    /* Save f for later use */
    movsd   %xmm3, -176(%rbp)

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
    movsd   7*8(%r11), %xmm15                /* q[i+1] */
    movsd   14*8(%r11), %xmm14               /* q[i+2] */

    /* Compute right face candidates P1,P2,P3 */
    /* P1 = (1/3) q[i-2] - (7/6) q[i-1] + (11/6) q[i] */
    movapd  %xmm0, %xmm18
    mulsd   %xmm14, %xmm18
    movapd  %xmm1, %xmm19
    mulsd   %xmm11, %xmm19
    movapd  %xmm2, %xmm20
    mulsd   %xmm12, %xmm20
    addsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -32(%rbp)                /* P1 */

    /* Note: xmm14 was overwritten, but we don't need q[i+2] here except for P3 */
    /* Save q[i+1] and q[i+2] if needed later */
    movsd   7*8(%r11), %xmm15                /* reload q[i+1] */
    movsd   14*8(%r11), %xmm14               /* reload q[i+2] */

    /* P2 = -(1/6) q[i-1] + (5/6) q[i] + (1/3) q[i+1] */
    movapd  %xmm1, %xmm18
    mulsd   %xmm10, %xmm18
    movapd  %xmm2, %xmm19
    mulsd   %xmm15, %xmm19
    movapd  %xmm16, %xmm20
    mulsd   %xmm14, %xmm20
    addsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -24(%rbp)                /* P2 */

    /* P3 = (1/3) q[i] + (5/6) q[i+1] - (1/6) q[i+2] */
    movapd  %xmm2, %xmm18
    mulsd   %xmm14, %xmm18
    movapd  %xmm15, %xmm19
    mulsd   %xmm15, %xmm19
    movapd  %xmm14, %xmm20
    mulsd   %xmm10, %xmm20
    addsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -16(%rbp)                /* P3 */

    /* Compute left face candidates M1,M2,M3 */
    /* M1 = -(1/6) q[i-2] + (5/6) q[i-1] + (1/3) q[i] */
    movapd  %xmm0, %xmm18
    mulsd   %xmm10, %xmm18
    movapd  %xmm1, %xmm19
    mulsd   %xmm15, %xmm19
    movapd  %xmm2, %xmm20
    mulsd   %xmm14, %xmm20
    addsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -48(%rbp)                /* M1 */

    /* M2 = (1/3) q[i-1] + (5/6) q[i] - (1/6) q[i+1] */
    movapd  %xmm1, %xmm18
    mulsd   %xmm14, %xmm18
    movapd  %xmm2, %xmm19
    mulsd   %xmm15, %xmm19
    movapd  %xmm15, %xmm20
    mulsd   %xmm10, %xmm20
    addsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -40(%rbp)                /* M2 */

    /* M3 = (11/6) q[i] - (7/6) q[i+1] + (1/3) q[i+2] */
    movapd  %xmm2, %xmm18
    mulsd   %xmm12, %xmm18
    movapd  %xmm15, %xmm19
    mulsd   %xmm11, %xmm19
    movapd  %xmm14, %xmm20
    mulsd   %xmm14, %xmm20
    subsd   %xmm19, %xmm18
    addsd   %xmm20, %xmm18
    movsd   %xmm18, -56(%rbp)                /* M3 */

    /* Compute beta1, beta2, beta3 */
    /* beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2 */
    /* tmp1 = q[i-2] - 2*q[i-1] + q[i] */
    movapd  %xmm0, %xmm18
    movapd  %xmm1, %xmm19
    addsd   %xmm19, %xmm19
    subsd   %xmm19, %xmm18
    addsd   %xmm2, %xmm18
    mulsd   %xmm18, %xmm18
    mulsd   %xmm9, %xmm18
    /* tmp2 = q[i-2] - 4*q[i-1] + 3*q[i] */
    movapd  %xmm0, %xmm19
    movapd  %xmm1, %xmm20
    addsd   %xmm20, %xmm20
    addsd   %xmm20, %xmm20
    subsd   %xmm20, %xmm19
    movapd  %xmm2, %xmm20
    addsd   %xmm20, %xmm20
    addsd   %xmm2, %xmm20
    addsd   %xmm20, %xmm19
    mulsd   %xmm19, %xmm19
    mulsd   %xmm8, %xmm19
    addsd   %xmm19, %xmm18
    movsd   %xmm18, -64(%rbp)                /* beta1 */

    /* beta2 = 13/12*(q[i-1]-2q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2 */
    movapd  %xmm1, %xmm18
    movapd  %xmm2, %xmm19
    addsd   %xmm19, %xmm19
    subsd   %xmm19, %xmm18
    addsd   %xmm15, %xmm18
    mulsd   %xmm18, %xmm18
    mulsd   %xmm9, %xmm18
    movapd  %xmm1, %xmm19
    subsd   %xmm15, %xmm19
    mulsd   %xmm19, %xmm19
    mulsd   %xmm8, %xmm19
    addsd   %xmm19, %xmm18
    movsd   %xmm18, -72(%rbp)                /* beta2 */

    /* beta3 = 13/12*(q[i]-2q[i+1]+q[i+2])^2 + 1/4*(3q[i]-4q[i+1]+q[i+2])^2 */
    movapd  %xmm2, %xmm18
    movapd  %xmm15, %xmm19
    addsd   %xmm19, %xmm19
    subsd   %xmm19, %xmm18
    addsd   %xmm14, %xmm18
    mulsd   %xmm18, %xmm18
    mulsd   %xmm9, %xmm18
    movapd  %xmm2, %xmm19
    addsd   %xmm19, %xmm19
    addsd   %xmm2, %xmm19
    movapd  %xmm15, %xmm20
    addsd   %xmm20, %xmm20
    addsd   %xmm20, %xmm20
    subsd   %xmm20, %xmm19
    addsd   %xmm14, %xmm19
    mulsd   %xmm19, %xmm19
    mulsd   %xmm8, %xmm19
    addsd   %xmm19, %xmm18
    movsd   %xmm18, -80(%rbp)                /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd   -64(%rbp), %xmm18
    subsd   -80(%rbp), %xmm18
    andpd   .L_abs_mask(%rip), %xmm18
    movsd   %xmm18, -88(%rbp)                /* tau5 */

    /* Compute alpha+_k and alpha-_k */
    /* alpha+_1 = 0.1 * (1 + tau5/(beta1+eps)) */
    movsd   -64(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm7, %xmm19
    movsd   %xmm19, -96(%rbp)                /* alpha+_1 */

    /* alpha+_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -72(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm6, %xmm19
    movsd   %xmm19, -104(%rbp)               /* alpha+_2 */

    /* alpha+_3 = 0.3 * (1 + tau5/(beta3+eps)) */
    movsd   -80(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm5, %xmm19
    movsd   %xmm19, -112(%rbp)               /* alpha+_3 */

    /* alpha-_1 = 0.3 * (1 + tau5/(beta1+eps)) */
    movsd   -64(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm5, %xmm19
    movsd   %xmm19, -120(%rbp)               /* alpha-_1 */

    /* alpha-_2 = 0.6 * (1 + tau5/(beta2+eps)) */
    movsd   -72(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm6, %xmm19
    movsd   %xmm19, -128(%rbp)               /* alpha-_2 */

    /* alpha-_3 = 0.1 * (1 + tau5/(beta3+eps)) */
    movsd   -80(%rbp), %xmm18
    addsd   %xmm13, %xmm18
    movsd   -88(%rbp), %xmm19
    divsd   %xmm18, %xmm19
    addsd   %xmm4, %xmm19
    mulsd   %xmm7, %xmm19
    movsd   %xmm19, -136(%rbp)               /* alpha-_3 */

    /* Sum alpha+ and alpha- */
    movsd   -96(%rbp), %xmm18
    addsd   -104(%rbp), %xmm18
    addsd   -112(%rbp), %xmm18
    movsd   %xmm18, -144(%rbp)               /* sum_ap */

    movsd   -120(%rbp), %xmm18
    addsd   -128(%rbp), %xmm18
    addsd   -136(%rbp), %xmm18
    movsd   %xmm18, -152(%rbp)               /* sum_am */

    /* Compute u+ = f * (omega+_1*P1 + omega+_2*P2 + omega+_3*P3) + (1-f)*q_i */
    movsd   -176(%rbp), %xmm3                /* f */
    movapd  %xmm3, %xmm18

    movsd   -96(%rbp), %xmm19
    divsd   -144(%rbp), %xmm19
    mulsd   -32(%rbp), %xmm19
    movsd   -104(%rbp), %xmm20
    divsd   -144(%rbp), %xmm20
    mulsd   -24(%rbp), %xmm20
    addsd   %xmm20, %xmm19
    movsd   -112(%rbp), %xmm20
    divsd   -144(%rbp), %xmm20
    mulsd   -16(%rbp), %xmm20
    addsd   %xmm20, %xmm19

    mulsd   %xmm3, %xmm19                    /* f * sum_omega_P */
    movapd  %xmm4, %xmm20
    subsd   %xmm3, %xmm20                    /* 1-f */
    mulsd   %xmm2, %xmm20                    /* (1-f)*q_i */
    addsd   %xmm20, %xmm19
    movsd   %xmm19, -160(%rbp)               /* u+ */

    /* Compute u- = f * (omega-_1*M1 + omega-_2*M2 + omega-_3*M3) + (1-f)*q_i */
    movsd   -120(%rbp), %xmm19
    divsd   -152(%rbp), %xmm19
    mulsd   -48(%rbp), %xmm19
    movsd   -128(%rbp), %xmm20
    divsd   -152(%rbp), %xmm20
    mulsd   -40(%rbp), %xmm20
    addsd   %xmm20, %xmm19
    movsd   -136(%rbp), %xmm20
    divsd   -152(%rbp), %xmm20
    mulsd   -56(%rbp), %xmm20
    addsd   %xmm20, %xmm19

    mulsd   %xmm3, %xmm19                    /* f * sum_omega_M */
    movapd  %xmm4, %xmm20
    subsd   %xmm3, %xmm20
    mulsd   %xmm2, %xmm20
    addsd   %xmm20, %xmm19
    movsd   %xmm19, -168(%rbp)               /* u- */

    /* Check (u+ - q_i)*(q_i - u-) <= 0? If so set both to q_i */
    movsd   -160(%rbp), %xmm19
    subsd   %xmm2, %xmm19                    /* u+ - q_i */
    movapd  %xmm2, %xmm20
    subsd   -168(%rbp), %xmm20               /* q_i - u- */
    mulsd   %xmm19, %xmm20
    xorpd   %xmm19, %xmm19
    ucomisd %xmm19, %xmm20
    ja      .Lno_clamp
    movsd   %xmm2, -160(%rbp)
    movsd   %xmm2, -168(%rbp)
.Lno_clamp:

    /* Store to qp and qm */
    /* qp index = 7*i + v */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r14, %rax
    leaq    (%r8,%rax,8), %r10               /* qp ptr */
    movsd   -160(%rbp), %xmm19
    movsd   %xmm19, (%r10)

    leaq    (%rcx,%rax,8), %r10              /* qm ptr */
    movsd   -168(%rbp), %xmm19
    movsd   %xmm19, (%r10)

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
    movsd   (%r10), %xmm18
    movsd   -8(%rbp), %xmm19
    maxsd   %xmm19, %xmm18
    movsd   %xmm18, (%r10)

    /* rho floor in qp */
    movsd   (%r11), %xmm18
    maxsd   %xmm19, %xmm18
    movsd   %xmm18, (%r11)

    /* p floor: v=4 => offset 4*8 */
    movsd   4*8(%r10), %xmm18
    movsd   -16(%rbp), %xmm19
    maxsd   %xmm19, %xmm18
    movsd   %xmm18, 4*8(%r10)

    movsd   4*8(%r11), %xmm18
    maxsd   %xmm19, %xmm18
    movsd   %xmm18, 4*8(%r11)

    /* next i */
    incq    %rbx
    jmp     .Lloop_i
.Lend_loop_i:

    /* Epilogue */
    addq    $200, %rsp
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
    .long 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff
