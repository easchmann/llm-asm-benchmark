    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    /* Arguments:
        rdi = n
        rsi = q
        rdx = flat
        xmm0 = smalldens
        xmm1 = smallpres
        rcx = qm
        r8  = qp
    */

    /* Save smalldens and smallpres in callee-saved registers */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* Zero loop counter i in r9 */
    xorl    %r9d, %r9d

.Lloop_i:
    cmpq    %rdi, %r9                      /* i < n */
    jge     .Lloop_i_end

    /* Load flat value f = flat[i] */
    vmovsd  (%rdx,%r9,8), %xmm13           /* f = flat[i] */

    /* Compute base pointer for q: q + 7*(i+2)*8 = q + 56*(i+2) */
    movq    %rsi, %r10
    leaq    14(%r10,%r9,8), %r10           /* r10 = q + 56*(i+2) (14 = 2*7, scaled by 8) */

    /* For v = 0..6 */
    xorl    %r11d, %r11d                   /* v = 0 */

.Lloop_v:
    cmpl    $7, %r11d
    jge     .Lloop_v_end

    /* Load s0..s4 from q */
    movsd   -112(%r10,%r11,8), %xmm0       /* s0 = cell i-2, var v */
    movsd   -56(%r10,%r11,8), %xmm1        /* s1 = cell i-1, var v */
    movsd   0(%r10,%r11,8), %xmm2          /* s2 = cell i, var v */
    movsd   56(%r10,%r11,8), %xmm3         /* s3 = cell i+1, var v */
    movsd   112(%r10,%r11,8), %xmm4        /* s4 = cell i+2, var v */

    /* Store s values on stack for reuse */
    vmovsd  %xmm0, -16(%rbp)
    vmovsd  %xmm1, -24(%rbp)
    vmovsd  %xmm2, -32(%rbp)
    vmovsd  %xmm3, -40(%rbp)
    vmovsd  %xmm4, -48(%rbp)

    /* Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd  %xmm0, %xmm7
    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8                    /* 2*s1 */
    subsd   %xmm8, %xmm7                    /* s0-2s1 */
    addsd   %xmm2, %xmm7                    /* s0-2s1+s2 */
    mulsd   %xmm7, %xmm7                    /* square */
    mulsd   .LC0(%rip), %xmm7               /* 13/12 * square */

    /* s0-4s1+3s2 */
    movapd  %xmm0, %xmm8
    movapd  %xmm1, %xmm9
    addsd   %xmm1, %xmm9
    addsd   %xmm1, %xmm9
    addsd   %xmm1, %xmm9                    /* 4*s1 */
    subsd   %xmm9, %xmm8                    /* s0-4s1 */
    movapd  %xmm2, %xmm9
    addsd   %xmm2, %xmm9
    addsd   %xmm2, %xmm9                    /* 3*s2 */
    addsd   %xmm9, %xmm8                    /* s0-4s1+3s2 */
    mulsd   %xmm8, %xmm8                    /* square */
    mulsd   .LC1(%rip), %xmm8               /* 1/4 * square */
    addsd   %xmm8, %xmm7                    /* b1 in xmm7 */

    /* Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    addsd   %xmm2, %xmm9                    /* 2*s2 */
    subsd   %xmm9, %xmm8
    addsd   %xmm3, %xmm8                    /* s1-2s2+s3 */
    mulsd   %xmm8, %xmm8                    /* square */
    mulsd   .LC0(%rip), %xmm8               /* 13/12 * square */

    movapd  %xmm1, %xmm9
    subsd   %xmm3, %xmm9                    /* s1-s3 */
    mulsd   %xmm9, %xmm9                    /* square */
    mulsd   .LC1(%rip), %xmm9               /* 1/4 * square */
    addsd   %xmm9, %xmm8                    /* b2 in xmm8 */

    /* Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3*s2-4s3+s4)^2 */
    movapd  %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    addsd   %xmm3, %xmm10                   /* 2*s3 */
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9                    /* s2-2s3+s4 */
    mulsd   %xmm9, %xmm9                    /* square */
    mulsd   .LC0(%rip), %xmm9               /* 13/12 * square */

    /* 3*s2-4*s3+s4 */
    movapd  %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10                   /* 3*s2 */
    movapd  %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11                   /* 4*s3 */
    subsd   %xmm11, %xmm10
    addsd   %xmm4, %xmm10                   /* 3*s2-4s3+s4 */
    mulsd   %xmm10, %xmm10                  /* square */
    mulsd   .LC1(%rip), %xmm10              /* 1/4 * square */
    addsd   %xmm10, %xmm9                   /* b3 in xmm9 */

    /* tau = |b1-b3| */
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10                   /* b1-b3 */
    andpd   .Labs_mask(%rip), %xmm10        /* tau = |b1-b3| */

    /* c1 = 1 + tau/(b1+eps) */
    movapd  %xmm7, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b1+eps */
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12                  /* tau/(b1+eps) */
    addsd   .LC2(%rip), %xmm12              /* c1 */

    /* c2 = 1 + tau/(b2+eps) */
    movapd  %xmm8, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b2+eps */
    movapd  %xmm10, %xmm13
    divsd   %xmm11, %xmm13                  /* tau/(b2+eps) */
    addsd   .LC2(%rip), %xmm13              /* c2 */

    /* c3 = 1 + tau/(b3+eps) */
    movapd  %xmm9, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b3+eps */
    movapd  %xmm10, %xmm0
    divsd   %xmm11, %xmm0                   /* tau/(b3+eps) */
    addsd   .LC2(%rip), %xmm0               /* c3 */

    /* Store c values on stack */
    vmovsd  %xmm12, -56(%rbp)               /* c1 */
    vmovsd  %xmm13, -64(%rbp)               /* c2 */
    vmovsd  %xmm0, -72(%rbp)                /* c3 */

    /* Right face: d = 0.1, 0.6, 0.3 */
    movapd  %xmm12, %xmm1
    mulsd   .LC4(%rip), %xmm1               /* a1 = 0.1*c1 */
    movapd  %xmm13, %xmm2
    mulsd   .LC5(%rip), %xmm2               /* a2 = 0.6*c2 */
    movapd  %xmm0, %xmm3
    mulsd   .LC6(%rip), %xmm3               /* a3 = 0.3*c3 */

    movapd  %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4                    /* sum = a1+a2+a3 */

    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                    /* w1 */
    movapd  %xmm2, %xmm6
    divsd   %xmm4, %xmm6                    /* w2 */
    movapd  %xmm3, %xmm7
    divsd   %xmm4, %xmm7                    /* w3 */

    /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
    /* reload s values */
    movsd   -16(%rbp), %xmm8                /* s0 */
    movsd   -24(%rbp), %xmm9                /* s1 */
    movsd   -32(%rbp), %xmm10               /* s2 */
    movsd   -40(%rbp), %xmm11               /* s3 */
    movsd   -48(%rbp), %xmm12               /* s4 */

    /* compute 2s0-7s1+11s2 */
    movapd  %xmm8, %xmm13
    addsd   %xmm8, %xmm13                   /* 2*s0 */
    movapd  %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14                   /* 7*s1 */
    subsd   %xmm14, %xmm13                  /* 2s0-7s1 */
    movapd  %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14                   /* 11*s2 */
    addsd   %xmm14, %xmm13                  /* 2s0-7s1+11s2 */
    mulsd   .LC7(%rip), %xmm13              /* /6 */
    mulsd   %xmm5, %xmm13                   /* *w1 */

    /* compute -s1+5s2+2s3 */
    movapd  %xmm9, %xmm14
    xorpd   %xmm15, %xmm15
    subsd   %xmm14, %xmm15                  /* -s1 */
    movapd  %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14                  /* 5*s2 */
    addsd   %xmm14, %xmm15
    movapd  %xmm11, %xmm14
    addsd   %xmm11, %xmm14                  /* 2*s3 */
    addsd   %xmm14, %xmm15                  /* -s1+5s2+2s3 */
    mulsd   .LC7(%rip), %xmm15              /* /6 */
    mulsd   %xmm6, %xmm15                   /* *w2 */
    addsd   %xmm15, %xmm13

    /* compute 2s2+5s3-s4 */
    movapd  %xmm10, %xmm14
    addsd   %xmm10, %xmm14                  /* 2*s2 */
    movapd  %xmm11, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm11, %xmm15                  /* 5*s3 */
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14                  /* -s4 */
    mulsd   .LC7(%rip), %xmm14              /* /6 */
    mulsd   %xmm7, %xmm14                   /* *w3 */
    addsd   %xmm14, %xmm13                  /* r in xmm13 */

    /* store r */
    vmovsd  %xmm13, -80(%rbp)

    /* Load c values again */
    movsd   -56(%rbp), %xmm12               /* c1 */
    movsd   -64(%rbp), %xmm13               /* c2 */
    movsd   -72(%rbp), %xmm0                /* c3 */

    /* Left face: d = 0.3, 0.6, 0.1 */
    movapd  %xmm12, %xmm1
    mulsd   .LC6(%rip), %xmm1               /* 0.3*c1 */
    movapd  %xmm13, %xmm2
    mulsd   .LC5(%rip), %xmm2               /* 0.6*c2 */
    movapd  %xmm0, %xmm3
    mulsd   .LC4(%rip), %xmm3               /* 0.1*c3 */

    movapd  %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4                    /* sum */

    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                    /* w1 */
    movapd  %xmm2, %xmm6
    divsd   %xmm4, %xmm6                    /* w2 */
    movapd  %xmm3, %xmm7
    divsd   %xmm4, %xmm7                    /* w3 */

    /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
    /* reload s values */
    movsd   -16(%rbp), %xmm8                /* s0 */
    movsd   -24(%rbp), %xmm9                /* s1 */
    movsd   -32(%rbp), %xmm10               /* s2 */
    movsd   -40(%rbp), %xmm11               /* s3 */
    movsd   -48(%rbp), %xmm12               /* s4 */

    /* compute -s0+5s1+2s2 */
    xorpd   %xmm15, %xmm15
    subsd   %xmm8, %xmm15                   /* -s0 */
    movapd  %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14                   /* 5*s1 */
    addsd   %xmm14, %xmm15
    movapd  %xmm10, %xmm14
    addsd   %xmm10, %xmm14                  /* 2*s2 */
    addsd   %xmm14, %xmm15                  /* -s0+5s1+2s2 */
    mulsd   .LC7(%rip), %xmm15              /* /6 */
    mulsd   %xmm5, %xmm15                   /* *w1 */

    /* compute 2s1+5s2-s3 */
    movapd  %xmm9, %xmm14
    addsd   %xmm9, %xmm14                   /* 2*s1 */
    movapd  %xmm10, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm10, %xmm13                  /* 5*s2 */
    addsd   %xmm13, %xmm14
    subsd   %xmm11, %xmm14                  /* -s3 */
    mulsd   .LC7(%rip), %xmm14              /* /6 */
    mulsd   %xmm6, %xmm14                   /* *w2 */
    addsd   %xmm14, %xmm15

    /* compute 11s2-7s3+2s4 */
    movapd  %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm10, %xmm14                  /* 11*s2 */
    movapd  %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13                  /* 7*s3 */
    subsd   %xmm13, %xmm14                  /* 11s2-7s3 */
    movapd  %xmm12, %xmm13
    addsd   %xmm12, %xmm13                  /* 2*s4 */
    addsd   %xmm13, %xmm14                  /* 11s2-7s3+2s4 */
    mulsd   .LC7(%rip), %xmm14              /* /6 */
    mulsd   %xmm7, %xmm14                   /* *w3 */
    addsd   %xmm14, %xmm15                  /* l in xmm15 */

    /* Load original s2 */
    movsd   -32(%rbp), %xmm10

    /* r = f*r + (1-f)*s2 */
    movsd   -80(%rbp), %xmm0                /* original r */
    movapd  %xmm13, %xmm1                   /* f */
    mulsd   %xmm0, %xmm1                    /* f*r */
    movapd  %xmm13, %xmm2                   /* f */
    mulsd   %xmm10, %xmm2                   /* f*s2 */
    movapd  .LC2(%rip), %xmm3               /* 1.0 */
    subsd   %xmm13, %xmm3                   /* 1-f */
    mulsd   %xmm10, %xmm3                   /* (1-f)*s2 */
    addsd   %xmm1, %xmm3                    /* new r */
    movapd  %xmm3, %xmm0                    /* r in xmm0 */

    /* l = f*l + (1-f)*s2 */
    movapd  %xmm13, %xmm1                   /* f */
    mulsd   %xmm15, %xmm1                   /* f*l */
    movapd  .LC2(%rip), %xmm3               /* 1.0 */
    subsd   %xmm13, %xmm3                   /* 1-f */
    mulsd   %xmm10, %xmm3                   /* (1-f)*s2 */
    addsd   %xmm1, %xmm3                    /* new l */
    movapd  %xmm3, %xmm15                   /* l in xmm15 */

    /* Check sign condition: (r-s2)*(s2-l) <= 0 */
    movapd  %xmm0, %xmm1
    subsd   %xmm10, %xmm1                   /* r-s2 */
    movapd  %xmm10, %xmm2
    subsd   %xmm15, %xmm2                   /* s2-l */
    mulsd   %xmm2, %xmm1                    /* product */
    xorpd   %xmm2, %xmm2                    /* 0.0 */
    ucomisd %xmm2, %xmm1
    ja      .Lno_clamp
    movapd  %xmm10, %xmm0                   /* r <- s2 */
    movapd  %xmm10, %xmm15                  /* l <- s2 */
.Lno_clamp:

    /* Store to qp and qm: qp[7*i+v] <- r, qm[7*i+v] <- l */
    movq    %r8, %rax
    movq    %rcx, %rbx
    imulq   $7, %r9, %r10
    addq    %r10, %rax
    addq    %r10, %rbx
    movsd   %xmm0, (%rax,%r11,8)
    movsd   %xmm15, (%rbx,%r11,8)

    incq    %r11
    jmp     .Lloop_v
.Lloop_v_end:

    /* Apply density and pressure clamping for this cell */
    movq    %r8, %rax
    movq    %rcx, %rbx
    imulq   $7, %r9, %r10
    addq    %r10, %rax
    addq    %r10, %rbx

    /* density clamp (index 0) */
    movsd   (%rax), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rax)
    movsd   (%rbx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rbx)

    /* pressure clamp (index 4) */
    movsd   32(%rax), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rax)
    movsd   32(%rbx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rbx)

    incq    %r9
    jmp     .Lloop_i
.Lloop_i_end:

    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
.LC0:  .double 1.0833333333333333   /* 13/12 */
.LC1:  .double 0.25
.LC2:  .double 1.0
.LC3:  .double 1e-36
.LC4:  .double 0.1
.LC5:  .double 0.6
.LC6:  .double 0.3
.LC7:  .double 0.16666666666666666 /* 1/6 */
.Labs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF
