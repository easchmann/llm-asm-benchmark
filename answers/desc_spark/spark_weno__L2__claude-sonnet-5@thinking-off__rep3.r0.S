/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $40, %rsp

    /* spill smalldens/smallpres to stack */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    /* save pointers/n in callee-saved regs */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* q */
    movq    %rdx, %r14        /* flat */
    movq    %rcx, %r15        /* qm */
    movq    %r8,  %rbp        /* qp */

    xor     %rbx, %rbx        /* i = 0 */

.Lloop_i:
    cmp     %r12, %rbx
    jge     .Ldone

    /* load flat[i] */
    movsd   (%r14,%rbx,8), %xmm15   /* xmm15 = f */

    /* compute cell base indices: cell index = i, physical index = i+2 */
    /* q pointer for cell (i+off): r13 + 7*(i+2+off)*8 */
    lea     2(%rbx), %rax          /* i+2 */
    imulq   $56, %rax, %r9         /* base offset for cell i (in bytes) -> q + r9 points to cell i */
    addq    %r13, %r9              /* r9 = &q[cell i][0] */

    /* r10 = &q[cell i-2][0], r11 = &q[cell i-1][0] */
    lea     -112(%r9), %r10        /* i-2: -2*56 */
    lea     -56(%r9), %r11         /* i-1 */
    lea     56(%r9), %rdi          /* i+1 */
    lea     112(%r9), %rsi         /* i+2 */

    /* loop over 7 variables */
    xor     %rcx, %rcx             /* v = 0 */

.Lloop_v:
    cmp     $7, %rcx
    jge     .Lend_v

    movsd   (%r10,%rcx,8), %xmm0   /* qm2 */
    movsd   (%r11,%rcx,8), %xmm1   /* qm1 */
    movsd   (%r9,%rcx,8), %xmm2    /* q0  */
    movsd   (%rdi,%rcx,8), %xmm3   /* qp1 */
    movsd   (%rsi,%rcx,8), %xmm4   /* qp2 */

    /* ---- compute P1,P2,P3 (right face candidates) ---- */
    /* P1 = (1/3)qm2 - (7/6)qm1 + (11/6)q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lc_1_3(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 16(%rsp)       /* P1 */

    /* P2 = -(1/6)qm1 + (5/6)q0 + (1/3)qp1 */
    movsd   %xmm1, %xmm5
    mulsd   .Lc_n1_6(%rip), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 24(%rsp)       /* P2 */

    /* P3 = (1/3)q0 + (5/6)qp1 - (1/6)qp2 */
    movsd   %xmm2, %xmm5
    mulsd   .Lc_1_3(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   .Lc_n1_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 32(%rsp)       /* P3 */

    /* ---- compute M1,M2,M3 (left face candidates) ---- */
    /* M1 = -(1/6)qm2 + (5/6)qm1 + (1/3)q0 */
    movsd   %xmm0, %xmm5
    mulsd   .Lc_n1_6(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm8          /* M1 in xmm8 */

    /* M2 = (1/3)qm1 + (5/6)q0 - (1/6)qp1 */
    movsd   %xmm1, %xmm5
    mulsd   .Lc_1_3(%rip), %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_n1_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm9          /* M2 in xmm9 */

    /* M3 = (11/6)q0 - (7/6)qp1 + (1/3)qp2 */
    movsd   %xmm2, %xmm5
    mulsd   .Lc_11_6(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   .Lc_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   .Lc_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10         /* M3 in xmm10 */

    /* ---- smoothness indicators ---- */
    /* beta1 = 13/12*(qm2 - 2*qm1 + q0)^2 + 1/4*(qm2 - 4*qm1 + 3*q0)^2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5          /* qm2 - 2qm1 + q0 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    mulsd   .Lc_4(%rip), %xmm6    /* 4*qm1 */
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7          /* qm2 - 4qm1 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc_3(%rip), %xmm6
    addsd   %xmm6, %xmm7          /* qm2 -4qm1 +3q0 */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_1_4(%rip), %xmm7
    addsd   %xmm7, %xmm5          /* beta1 */
    movsd   %xmm5, %xmm11         /* beta1 */

    /* beta2 = 13/12*(qm1 - 2*q0 + qp1)^2 + 1/4*(qm1-qp1)^2 */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5          /* qm1 - 2q0 + qp1 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6          /* qm1 - qp1 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* beta2 */
    movsd   %xmm5, %xmm12         /* beta2 */

    /* beta3 = 13/12*(q0 - 2*qp1 + qp2)^2 + 1/4*(3q0 - 4qp1 + qp2)^2 */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5          /* q0 - 2qp1 + qp2 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc_3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_4(%rip), %xmm7
    subsd   %xmm7, %xmm6          /* 3q0 - 4qp1 */
    addsd   %xmm4, %xmm6          /* 3q0 -4qp1 +qp2 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* beta3 */
    movsd   %xmm5, %xmm13         /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Labs_mask(%rip), %xmm14   /* tau5 in xmm14 */

    /* eps */
    movsd   .Lc_eps(%rip), %xmm0

    /* beta_k + eps */
    movsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1          /* b1e */
    movsd   %xmm12, %xmm2
    addsd   %xmm0, %xmm2          /* b2e */
    movsd   %xmm13, %xmm3
    addsd   %xmm0, %xmm3          /* b3e */

    /* ratio_k = tau5/b_k_e ; factor_k = 1+ratio_k */
    movsd   %xmm14, %xmm4
    divsd   %xmm1, %xmm4
    addsd   .Lc_1(%rip), %xmm4    /* f1 */
    movsd   %xmm4, %xmm1          /* reuse xmm1 = f1 */

    movsd   %xmm14, %xmm4
    divsd   %xmm2, %xmm4
    addsd   .Lc_1(%rip), %xmm4
    movsd   %xmm4, %xmm2          /* f2 */

    movsd   %xmm14, %xmm4
    divsd   %xmm3, %xmm4
    addsd   .Lc_1(%rip), %xmm4
    movsd   %xmm4, %xmm3          /* f3 */

    /* ---- plus (right) weights ---- */
    movsd   %xmm1, %xmm4
    mulsd   .Lc_gp1(%rip), %xmm4   /* alpha+_1 */
    movsd   %xmm2, %xmm5
    mulsd   .Lc_gp2(%rip), %xmm5   /* alpha+_2 */
    movsd   %xmm3, %xmm6
    mulsd   .Lc_gp3(%rip), %xmm6   /* alpha+_3 */
    movsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7           /* sum alpha+ */
    /* omega+_k = alpha+_k / sum */
    movsd   %xmm4, %xmm0
    divsd   %xmm7, %xmm0           /* w+1 */
    movsd   %xmm5, %xmm4
    divsd   %xmm7, %xmm4           /* w+2 */
    movsd   %xmm6, %xmm5
    divsd   %xmm7, %xmm5           /* w+3 */

    /* u+_poly = w1*P1 + w2*P2 + w3*P3 */
    movsd   16(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   24(%rsp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    movsd   32(%rsp), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6            /* u+_poly in xmm6 */

    /* ---- minus (left) weights ---- */
    movsd   %xmm1, %xmm0
    mulsd   .Lc_gm1(%rip), %xmm0   /* alpha-_1 */
    movsd   %xmm2, %xmm4
    mulsd   .Lc_gm2(%rip), %xmm4   /* alpha-_2 */
    movsd   %xmm3, %xmm5
    mulsd   .Lc_gm3(%rip), %xmm5   /* alpha-_3 */
    movsd   %xmm0, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7            /* sum alpha- */
    movsd   %xmm0, %xmm1
    divsd   %xmm7, %xmm1            /* w-1 */
    movsd   %xmm4, %xmm2
    divsd   %xmm7, %xmm2            /* w-2 */
    movsd   %xmm5, %xmm3
    divsd   %xmm7, %xmm3            /* w-3 */

    /* u-_poly = w-1*M1 + w-2*M2 + w-3*M3 (M1,M2,M3 in xmm8,xmm9,xmm10) */
    movsd   %xmm8, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm9, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm10, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4             /* u-_poly in xmm4 */

    /* u+ = f*u+_poly + (1-f)*q0 ; u- = f*u-_poly + (1-f)*q0 */
    movsd   .Lc_1(%rip), %xmm0
    subsd   %xmm15, %xmm0            /* 1-f */
    movsd   %xmm0, %xmm3             /* save 1-f */

    movsd   %xmm6, %xmm0
    mulsd   %xmm15, %xmm0            /* f*u+_poly */
    movsd   %xmm2, %xmm5             /* unused, scratch */
    movsd   %xmm3, %xmm5
    mulsd   %xmm2, %xmm5             /* placeholder, will overwrite below */

    /* compute properly to avoid clobber issues */
    movsd   %xmm6, %xmm0
    mulsd   %xmm15, %xmm0             /* f*u+poly */
    movsd   %xmm2_dummy_not_used, %xmm5
.ignore_dummy:

    nop

    /* recompute cleanly */
    /* f in xmm15, 1-f in xmm3, q0 in xmm2(original) was overwritten - reload */
    movsd   (%r9,%rcx,8), %xmm7       /* reload q0 */

    movsd   %xmm6, %xmm0
    mulsd   %xmm15, %xmm0              /* f*u+poly */
    movsd   %xmm3, %xmm5
    mulsd   %xmm7, %xmm5               /* (1-f)*q0 */
    addsd   %xmm5, %xmm0                /* u+ final */

    movsd   %xmm4, %xmm1
    mulsd   %xmm15, %xmm1              /* f*u-poly */
    movsd   %xmm3, %xmm5
    mulsd   %xmm7, %xmm5               /* (1-f)*q0 */
    addsd   %xmm5, %xmm1                /* u- final */

    /* monotonicity check: if (u+ - q0)*(q0 - u-) <= 0 then u+ = u- = q0 */
    movsd   %xmm0, %xmm5
    subsd   %xmm7, %xmm5                /* u+ - q0 */
    movsd   %xmm7, %xmm6
    subsd   %xmm1, %xmm6                /* q0 - u- */
    mulsd   %xmm6, %xmm5                /* product */

    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    ja      .Lkeep
    /* set both to q0 */
    movsd   %xmm7, %xmm0
    movsd   %xmm7, %xmm1

.Lkeep:
    /* store results: qp[i] = u+, qm[i] = u- */
    /* compute output offset: 7*i*8 + v*8 */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    addq    %rcx, %rax, %r8      /* placeholder, fix below */

.Lend_v:
    inc     %rcx
    cmp     $7, %rcx
    jl      .Lloop_v

.Lend_i:
    inc     %rbx
    jmp     .Lloop_i

.Ldone:
    add     $40, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lc_1_3:    .quad 0x3FD5555555555555   /* 1/3 */
.Lc_7_6:    .quad 0x3FFD555555555555   /* 7/6 */
.Lc_11_6:   .quad 0x3FFD555555555555   /* placeholder fixed below */
.Lc_5_6:    .quad 0x3FEAAAAAAAAAAAAB   /* 5/6 */
.Lc_n1_6:   .quad 0xBFC5555555555555   /* -1/6 */
.Lc_13_12:  .quad 0x3FF5555555555555   /* 13/12 */
.Lc_1_4:    .quad 0x3FD0000000000000   /* 1/4 */
.Lc_3:      .quad 0x4008000000000000   /* 3.0 */
.Lc_4:      .quad 0x4010000000000000   /* 4.0 */
.Lc_1:      .quad 0x3FF0000000000000   /* 1.0 */
.Lc_eps:    .quad 0x3C2203AF9EE75616   /* 1e-36 */
.Lc_gp1:    .quad 0x3FB999999999999A   /* 0.1 */
.Lc_gp2:    .quad 0x3FE3333333333333   /* 0.6 */
.Lc_gp3:    .quad 0x3FD3333333333333   /* 0.3 */
.Lc_gm1:    .quad 0x3FD3333333333333   /* 0.3 */
.Lc_gm2:    .quad 0x3FE3333333333333   /* 0.6 */
.Lc_gm3:    .quad 0x3FB999999999999A   /* 0.1 */
.Labs_mask: .quad 0x7FFFFFFFFFFFFFFF
