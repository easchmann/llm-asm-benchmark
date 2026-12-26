/* spark_weno.S
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 *
 * Strategy: scalar SSE2 implementation, variable-by-variable, cell-by-cell.
 * Uses the stack for per-cell temporaries to avoid register pressure issues.
 */

    .text
    .globl spark_weno
    .type spark_weno, @function

/* Stack frame (relative to rsp after sub), size 96, 16-byte aligned:
 *  0: smalldens (double)
 *  8: smallpres (double)
 * 16: f (double)           flat[i]
 * 24: q0 (double)
 * 32: P1
 * 40: P2
 * 48: P3
 * 56: M1
 * 64: M2
 * 72: M3
 * 80: uP
 * 88: uM
 */

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $96, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    testq   %rdi, %rdi
    jle     .Lall_done

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r12        /* q base */
    movq    %rdx, %r13        /* flat base */
    movq    %rcx, %r14        /* qm base */
    movq    %r8,  %rbp        /* qp base */

    xorq    %rbx, %rbx        /* i = 0 */

.Lloop_i:
    cmpq    %r15, %rbx
    jge     .Lclamp_pass

    /* f = flat[i] */
    movsd   (%r13,%rbx,8), %xmm0
    movsd   %xmm0, 16(%rsp)

    /* pointer to cell i (q index i+2), var 0 */
    leaq    2(%rbx), %r9
    imulq   $56, %r9, %r9
    addq    %r12, %r9             /* r9 = &q[i][0] */

    leaq    -112(%r9), %r10       /* &q[i-2][0] */
    leaq    -56(%r9), %r11        /* &q[i-1][0] */
    leaq    56(%r9), %rax         /* &q[i+1][0] */
    leaq    112(%r9), %rdx        /* &q[i+2][0] */

    /* output base offsets */
    imulq   $56, %rbx, %rsi
    leaq    (%r14,%rsi), %r8       /* &qm[i][0] */
    leaq    (%rbp,%rsi), %rsi      /* &qp[i][0] */
    /* save r8,rsi (out pointers) - need across inner loop; they survive since
       inner loop doesn't touch r8/rsi except via explicit stores */

    xorq    %rcx, %rcx             /* variable v = 0..6 */

.Lloop_v:
    cmpq    $7, %rcx
    jge     .Lnext_i

    movsd   (%r10,%rcx,8), %xmm0   /* qm2 */
    movsd   (%r11,%rcx,8), %xmm1   /* qm1 */
    movsd   (%r9,%rcx,8),  %xmm2   /* q0  */
    movsd   (%rax,%rcx,8), %xmm3   /* qp1 */
    movsd   (%rdx,%rcx,8), %xmm4   /* qp2 */
    movsd   %xmm2, 24(%rsp)        /* save q0 */

    /* ---------- beta1 ---------- */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5           /* qm2-2*qm1+q0 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_3(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* qm2-4qm1+3q0 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* beta1 */
    movsd   %xmm5, %xmm8             /* xmm8 = beta1 (persist) */

    /* ---------- beta2 ---------- */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm9             /* xmm9 = beta2 */

    /* ---------- beta3 ---------- */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc_3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10             /* xmm10 = beta3 */

    /* tau5 = |beta1-beta3| */
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Lc_absmask(%rip), %xmm11  /* xmm11 = tau5 */

    /* factors: factorK = 1 + tau5/(betaK+eps) */
    movsd   %xmm8, %xmm5
    addsd   .Lc_eps(%rip), %xmm5
    movsd   %xmm11, %xmm12
    divsd   %xmm5, %xmm12
    addsd   .Lc_1(%rip), %xmm12      /* xmm12 = factor1 */

    movsd   %xmm9, %xmm5
    addsd   .Lc_eps(%rip), %xmm5
    movsd   %xmm11, %xmm13
    divsd   %xmm5, %xmm13
    addsd   .Lc_1(%rip), %xmm13      /* xmm13 = factor2 */

    movsd   %xmm10, %xmm5
    addsd   .Lc_eps(%rip), %xmm5
    movsd   %xmm11, %xmm14
    divsd   %xmm5, %xmm14
    addsd   .Lc_1(%rip), %xmm14      /* xmm14 = factor3 */

    /* alphaP_k = gammaP_k * factorK */
    movsd   %xmm12, %xmm0
    mulsd   .Lc_gP1(%rip), %xmm0     /* alphaP1 */
    movsd   %xmm13, %xmm1
    mulsd   .Lc_gP2(%rip), %xmm1     /* alphaP2 */
    movsd   %xmm14, %xmm2
    mulsd   .Lc_gP3(%rip), %xmm2     /* alphaP3 */

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3             /* sumP */

    divsd   %xmm3, %xmm0             /* omegaP1 */
    divsd   %xmm3, %xmm1             /* omegaP2 */
    divsd   %xmm3, %xmm2             /* omegaP3 */

    /* keep omegaP1,2,3 in xmm0,xmm1,xmm2 */

    /* alphaM_k = gammaM_k * factorK */
    movsd   %xmm12, %xmm4
    mulsd   .Lc_gM1(%rip), %xmm4     /* alphaM1 */
    movsd   %xmm13, %xmm5
    mulsd   .Lc_gM2(%rip), %xmm5     /* alphaM2 */
    movsd   %xmm14, %xmm6
    mulsd   .Lc_gM3(%rip), %xmm6     /* alphaM3 */

    movsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7              /* sumM */

    divsd   %xmm7, %xmm4              /* omegaM1 */
    divsd   %xmm7, %xmm5              /* omegaM2 */
    divsd   %xmm7, %xmm6              /* omegaM3 */

    /* Now recompute candidate values P1,P2,P3,M1,M2,M3 from q values.
       Reload q neighbors (they are still available from memory). */
    movsd   (%r10,%rcx,8), %xmm8    /* qm2 */
    movsd   (%r11,%rcx,8), %xmm9    /* qm1 */
    movsd   24(%rsp), %xmm10        /* q0 */
    movsd   (%rax,%rcx,8), %xmm11   /* qp1 */
    movsd   (%rdx,%rcx,8), %xmm12   /* qp2 */

    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd   %xmm8, %xmm13
    mulsd   .Lc_1_3(%rip), %xmm13
    movsd   %xmm9, %xmm14
    mulsd   .Lc_7_6(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm10, %xmm14
    mulsd   .Lc_11_6(%rip), %xmm14
    addsd   %xmm14, %xmm13            /* P1 */
    movsd   %xmm13, 32(%rsp)

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*qp1 */
    movsd   %xmm9, %xmm13
    mulsd   .Lc_n1_6(%rip), %xmm13
    movsd   %xmm10, %xmm14
    mulsd   .Lc_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Lc_1_3(%rip), %xmm14
    addsd   %xmm14, %xmm13            /* P2 */
    movsd   %xmm13, 40(%rsp)

    /* P3 = 1/3*q0 + 5/6*qp1 - 1/6*qp2 */
    movsd   %xmm10, %xmm13
    mulsd   .Lc_1_3(%rip), %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Lc_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm12, %xmm14
    mulsd   .Lc_n1_6(%rip), %xmm14
    addsd   %xmm14, %xmm13            /* P3 */
    movsd   %xmm13, 48(%rsp)

    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd   %xmm8, %xmm13
    mulsd   .Lc_n1_6(%rip), %xmm13
    movsd   %xmm9, %xmm14
    mulsd   .Lc_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm10, %xmm14
    mulsd   .Lc_1_3(%rip), %xmm14
    addsd   %xmm14, %xmm13            /* M1 */
    movsd   %xmm13, 56(%rsp)

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*qp1 */
    movsd   %xmm9, %xmm13
    mulsd   .Lc_1_3(%rip), %xmm13
    movsd   %xmm10, %xmm14
    mulsd   .Lc_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Lc_n1_6(%rip), %xmm14
    addsd   %xmm14, %xmm13             /* M2 */
    movsd   %xmm13, 64(%rsp)

    /* M3 = 11/6*q0 - 7/6*qp1 + 1/3*qp2 */
    movsd   %xmm10, %xmm13
    mulsd   .Lc_11_6(%rip), %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Lc_7_6(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm12, %xmm14
    mulsd   .Lc_1_3(%rip), %xmm14
    addsd   %xmm14, %xmm13              /* M3 */
    movsd   %xmm13, 72(%rsp)

    /* uP_sum = omegaP1*P1 + omegaP2*P2 + omegaP3*P3 */
    movsd   32(%rsp), %xmm13
    mulsd   %xmm0, %xmm13
    movsd   40(%rsp), %xmm14
    mulsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm13
    movsd   48(%rsp), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13               /* uP_sum */

    /* uM_sum = omegaM1*M1 + omegaM2*M2 + omegaM3*M3 */
    movsd   56(%rsp), %xmm14
    mulsd   %xmm4, %xmm14
    movsd   %xmm14, %xmm15
    movsd   64(%rsp), %xmm14
    mulsd   %xmm5, %xmm14
    addsd   %xmm14, %xmm15
    movsd   72(%rsp), %xmm14
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm15                /* uM_sum */

    /* f and (1-f) */
    movsd   16(%rsp), %xmm0            /* f */
    movsd   .Lc_1(%rip), %xmm1
    subsd   %xmm0, %xmm1               /* 1-f */

    movsd   %xmm10, %xmm2               /* q0 */

    /* uP = f*uP_sum + (1-f)*q0 */
    mulsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm13                /* uP final */

    /* uM = f*uM_sum + (1-f)*q0 */
    mulsd   %xmm0, %xmm15
    movsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm15                /* uM final */

    /* monotonic check: if (uP-q0)*(q0-uM) <= 0 then uP=uM=q0 */
    movsd   %xmm13, %xmm3
    subsd   %xmm2, %xmm3                 /* uP - q0 */
    movsd   %xmm2, %xmm4
    subsd   %xmm15, %xmm4                /* q0 - uM */
    mulsd   %xmm4, %xmm3                 /* product */

    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm3                 /* compare product vs 0 */
    ja      .Lkeep
    /* product <= 0 (includes NaN-safe: comisd with <=; use jbe logic) */
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm15
.Lkeep:

    /* store results: qm[i][v] = uM (xmm15), qp[i][v] = uP (xmm13) */
    movsd   %xmm15, (%r8,%rcx,8)
    movsd   %xmm13, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lloop_v

.Lnext_i:
    incq    %rbx
    jmp     .Lloop_i

.Lclamp_pass:
    /* clamp density (var0) and pressure (var4) in qm and qp for all n cells */
    movsd   0(%rsp), %xmm0        /* smalldens */
    movsd   8(%rsp), %xmm1        /* smallpres */

    xorq    %rbx, %rbx
.Lclamp_loop:
    cmpq    %r15, %rbx
    jge     .Lall_done

    imulq   $56, %rbx, %rsi

    /* qm density */
    movsd   (%r14,%rsi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14,%rsi)
    /* qm pressure (offset 4*8=32) */
    movsd   32(%r14,%rsi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r14,%rsi)

    /* qp density */
    movsd   (%rbp,%rsi), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbp,%rsi)
    /* qp pressure */
    movsd   32(%rbp,%rsi), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rbp,%rsi)

    incq    %rbx
    jmp     .Lclamp_loop

.Lall_done:
    add     $96, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lc_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lc_1_3:   .double 0.3333333333333333
.Lc_7_6:   .double 1.1666666666666667
.Lc_11_6:  .double 1.8333333333333333
.Lc_n1_6:  .double -0.16666666666666666
.Lc_5_6:   .double 0.8333333333333334
.Lc_13_12: .double 1.0833333333333333
.Lc_1_4:   .double 0.25
.Lc_3:     .double 3.0
.Lc_4:     .double 4.0
.Lc_1:     .double 1.0
.Lc_eps:   .double 1e-36
.Lc_gP1:   .double 0.1
.Lc_gP2:   .double 0.6
.Lc_gP3:   .double 0.3
.Lc_gM1:   .double 0.3
.Lc_gM2:   .double 0.6
.Lc_gM3:   .double 0.1
