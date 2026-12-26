/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64:
 *   rdi = n, rsi = q, rdx = flat, xmm0=smalldens, xmm1=smallpres,
 *   rcx = qm, r8 = qp
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

/* Stack frame offsets (relative to rsp after sub) */
/* 0: smalldens, 8: smallpres, 16..: scratch doubles */
#define FR_SMALLDENS 0
#define FR_SMALLPRES 8
#define FR_T0 16
#define FR_T1 24
#define FR_T2 32
#define FR_T3 40
#define FR_T4 48
#define FR_T5 56
#define FR_SIZE 64

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    subq    $FR_SIZE, %rsp
    movsd   %xmm0, FR_SMALLDENS(%rsp)
    movsd   %xmm1, FR_SMALLPRES(%rsp)

    /* registers used through the loop:
       rdi = n
       rsi = q
       rdx = flat
       rcx = qm
       r8  = qp
       r9  = i
    */
    xorq    %r9, %r9

.Lloop_i:
    cmpq    %rdi, %r9
    jge     .Lend_loop

    /* pointer to q_{i-2} row = q + 56*i */
    movq    %r9, %rax
    imulq   $56, %rax
    addq    %rsi, %rax
    movq    %rax, %r10          /* &q_{i-2} */
    leaq    56(%r10), %r11      /* &q_{i-1} */
    leaq    112(%r10), %r12     /* &q_i     */
    leaq    168(%r10), %r13     /* &q_{i+1} */
    leaq    224(%r10), %r14     /* &q_{i+2} */

    /* flat[i] */
    movsd   (%rdx,%r9,8), %xmm9     /* xmm9 = f, keep across var loop */
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm9, %xmm10            /* xmm10 = 1 - f, keep across var loop */

    /* output cell pointers */
    movq    %r9, %rax
    imulq   $56, %rax
    addq    %rcx, %rax
    movq    %rax, %rbp          /* qm_i */
    movq    %r9, %rax
    imulq   $56, %rax
    addq    %r8, %rax
    movq    %rax, %rbx          /* qp_i */

    xorq    %r15, %r15          /* v = 0..6 */

.Lloop_v:
    cmpq    $7, %r15
    jge     .Lnext_i

    movsd   (%r10,%r15,8), %xmm0   /* qm2 */
    movsd   (%r11,%r15,8), %xmm1   /* qm1 */
    movsd   (%r12,%r15,8), %xmm2   /* q0  */
    movsd   (%r13,%r15,8), %xmm3   /* qp1 */
    movsd   (%r14,%r15,8), %xmm4   /* qp2 */

    /* ---------- P1,P2,P3 ---------- */
    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T0(%rsp)      /* P1 */

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*qp1 */
    movsd   .Lcn1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T1(%rsp)      /* P2 */

    /* P3 = 1/3*q0 + 5/6*qp1 - 1/6*qp2 */
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lcn1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T2(%rsp)      /* P3 */

    /* ---------- M1,M2,M3 ---------- */
    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd   .Lcn1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T3(%rsp)      /* M1 */

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*qp1 */
    movsd   .Lc1_3(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .Lc5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lcn1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T4(%rsp)      /* M2 */

    /* M3 = 11/6*q0 - 7/6*qp1 + 1/3*qp2 */
    movsd   .Lc11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc1_3(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, FR_T5(%rsp)      /* M3 */

    /* ---------- beta1, beta2, beta3 ---------- */
    /* a = qm2 - 2*qm1 + q0 */
    movsd   %xmm0, %xmm6
    movsd   .Lc2(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc13_12(%rip), %xmm7
    mulsd   %xmm6, %xmm7            /* 13/12*a^2 */

    /* b = qm2 - 4*qm1 + 3*q0 */
    movsd   %xmm0, %xmm6
    movsd   .Lc4(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm6
    movsd   .Lc3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc1_4(%rip), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7            /* xmm7 = beta1 */
    movsd   %xmm7, %xmm11           /* keep beta1 in xmm11 */

    /* c = qm1 - 2*q0 + qp1 */
    movsd   %xmm1, %xmm6
    movsd   .Lc2(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc13_12(%rip), %xmm7
    mulsd   %xmm6, %xmm7

    /* d = qm1 - qp1 */
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc1_4(%rip), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7             /* xmm7 = beta2 */
    movsd   %xmm7, %xmm12            /* keep beta2 in xmm12 */

    /* e = q0 - 2*qp1 + qp2 */
    movsd   %xmm2, %xmm6
    movsd   .Lc2(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc13_12(%rip), %xmm7
    mulsd   %xmm6, %xmm7

    /* g = 3*q0 - 4*qp1 + qp2 */
    movsd   .Lc3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lc4(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   .Lc1_4(%rip), %xmm8
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm7             /* xmm7 = beta3 */
    movsd   %xmm7, %xmm13            /* keep beta3 in xmm13 */

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    movsd   .Labsmask(%rip), %xmm6
    andpd   %xmm6, %xmm14            /* xmm14 = tau5 */

    movsd   .Leps(%rip), %xmm15      /* eps, keep */

    /* ---- compute right-face weights (omega+) ---- */
    /* alpha_k = gamma_k * (1 + tau5/(beta_k+eps)) */
    /* alpha1+ */
    movsd   %xmm11, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    divsd   %xmm0, %xmm1
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm1, %xmm0
    movsd   .Lgp1(%rip), %xmm1
    mulsd   %xmm0, %xmm1             /* alpha1+ */

    /* alpha2+ */
    movsd   %xmm12, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm2
    divsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm2, %xmm0
    movsd   .Lgp2(%rip), %xmm2
    mulsd   %xmm0, %xmm2             /* alpha2+ */

    /* alpha3+ */
    movsd   %xmm13, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm3
    divsd   %xmm0, %xmm3
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm3, %xmm0
    movsd   .Lgp3(%rip), %xmm3
    mulsd   %xmm0, %xmm3             /* alpha3+ */

    /* sum = alpha1+alpha2+alpha3 */
    movsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0              /* xmm0 = sum+ */

    /* omega_k = alpha_k / sum */
    divsd   %xmm0, %xmm1              /* omega1+ */
    divsd   %xmm0, %xmm2              /* omega2+ */
    divsd   %xmm0, %xmm3              /* omega3+ */

    /* u+ partial = omega1*P1 + omega2*P2 + omega3*P3 */
    movsd   FR_T0(%rsp), %xmm4
    mulsd   %xmm4, %xmm1
    movsd   FR_T1(%rsp), %xmm4
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   FR_T2(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1               /* xmm1 = sum_k omega+_k P_k */

    /* u+ = f*xmm1 + (1-f)*q0 */
    mulsd   %xmm9, %xmm1
    movsd   %xmm2, %xmm0               /* reuse */
    movsd   (%r12,%r15,8), %xmm0       /* q0 reload (var untouched) */
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm1                /* xmm1 = u+ */

    /* ---- compute left-face weights (omega-) ---- */
    movsd   %xmm11, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm2
    divsd   %xmm0, %xmm2
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm2, %xmm0
    movsd   .Lgm1(%rip), %xmm2
    mulsd   %xmm0, %xmm2              /* alpha1- */

    movsd   %xmm12, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm3
    divsd   %xmm0, %xmm3
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm3, %xmm0
    movsd   .Lgm2(%rip), %xmm3
    mulsd   %xmm0, %xmm3              /* alpha2- */

    movsd   %xmm13, %xmm0
    addsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm4
    divsd   %xmm0, %xmm4
    movsd   .Lone(%rip), %xmm0
    addsd   %xmm4, %xmm0
    movsd   .Lgm3(%rip), %xmm4
    mulsd   %xmm0, %xmm4              /* alpha3- */

    movsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0               /* sum- */

    divsd   %xmm0, %xmm2               /* omega1- */
    divsd   %xmm0, %xmm3               /* omega2- */
    divsd   %xmm0, %xmm4               /* omega3- */

    movsd   FR_T3(%rsp), %xmm5
    mulsd   %xmm5, %xmm2
    movsd   FR_T4(%rsp), %xmm5
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    movsd   FR_T5(%rsp), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2                /* xmm2 = sum_k omega-_k M_k */

    mulsd   %xmm9, %xmm2
    movsd   (%r12,%r15,8), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm2                 /* xmm2 = u- */

    /* monotonicity check: if (u+ - q0)*(q0 - u-) <= 0 then u+=u-=q0 */
    movsd   (%r12,%r15,8), %xmm6         /* q0 */
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7                 /* u+ - q0 */
    movsd   %xmm6, %xmm8
    subsd   %xmm2, %xmm8                 /* q0 - u- */
    mulsd   %xmm8, %xmm7                 /* product */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm7
    ja      .Lkeep
    /* set both to q0 */
    movsd   %xmm6, %xmm1
    movsd   %xmm6, %xmm2

.Lkeep:
    /* store qp_i[v] = u+ (xmm1), qm_i[v] = u- (xmm2) */
    movsd   %xmm1, (%rbx,%r15,8)
    movsd   %xmm2, (%rbp,%r15,8)

    incq    %r15
    jmp     .Lloop_v

.Lnext_i:
    incq    %r9
    jmp     .Lloop_i

.Lend_loop:
    /* final clamp pass: for each cell, rho=max(smalldens,rho), p=max(smallpres,p) */
    movsd   FR_SMALLDENS(%rsp), %xmm0
    movsd   FR_SMALLPRES(%rsp), %xmm1
    xorq    %r9, %r9

.Lclamp_loop:
    cmpq    %rdi, %r9
    jge     .Lclamp_done

    movq    %r9, %rax
    imulq   $56, %rax
    addq    %rcx, %rax           /* qm + 56*i */
    movq    %r9, %rbx
    imulq   $56, %rbx
    addq    %r8, %rbx            /* qp + 56*i */

    /* rho: offset 0 */
    movsd   (%rax), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax)
    movsd   (%rbx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbx)

    /* p: offset 4*8 = 32 */
    movsd   32(%rax), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rax)
    movsd   32(%rbx), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rbx)

    incq    %r9
    jmp     .Lclamp_loop

.Lclamp_done:
    addq    $FR_SIZE, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lone:      .double 1.0
.Leps:      .double 1e-36
.Lc1_3:     .double 0.333333333333333333333
.Lc2_3:     .double 0.666666666666666666667
.Lc7_6:     .double 1.166666666666666666667
.Lc11_6:    .double 1.833333333333333333333
.Lcn1_6:    .double -0.166666666666666666667
.Lc5_6:     .double 0.833333333333333333333
.Lc13_12:   .double 1.083333333333333333333
.Lc1_4:     .double 0.25
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lgp1:      .double 0.1
.Lgp2:      .double 0.6
.Lgp3:      .double 0.3
.Lgm1:      .double 0.3
.Lgm2:      .double 0.6
.Lgm3:      .double 0.1
    .align 16
.Labsmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
