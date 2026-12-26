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

    /* Save smalldens and smallpres */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* Zero loop counter i in r9 */
    xorl    %r9d, %r9d

.Lloop_i:
    cmpq    %rdi, %r9                      /* i < n */
    jge     .Lloop_i_end

    /* Load flat value f = flat[i] */
    movq    %rdx, %rax
    vmovsd  (%rax,%r9,8), %xmm13           /* f = flat[i] */

    /* Pointer to q base for this cell: q + 7*(i+2)*8 = q + 56*(i+2) */
    leaq    14(%rsi,%r9,8), %r10           /* r10 = q + 8*(7*i+14) = q + 56*(i+2) */

    /* For v = 0..6 */
    xorl    %r11d, %r11d                   /* v = 0 */

.Lloop_v:
    cmpl    $7, %r11d
    jge     .Lloop_v_end

    /* Load s0..s4 from q for this cell */
    /* s0 = q[i][v] (cell i-2+2 = i) -> offset 0 from r10 */
    /* s1 = q[i+1][v] -> offset 56 bytes */
    /* s2 = q[i+2][v] -> offset 112 bytes */
    /* s3 = q[i+3][v] -> offset 168 bytes */
    /* s4 = q[i+4][v] -> offset 224 bytes */

    movq    %r10, %rax
    subq    $112, %rax                      /* offset to s0 (cell i) */
    movsd   (%rax,%r11,8), %xmm0            /* s0 */
    movsd   56(%rax,%r11,8), %xmm1          /* s1 */
    movsd   112(%rax,%r11,8), %xmm2         /* s2 */
    movsd   168(%rax,%r11,8), %xmm3         /* s3 */
    movsd   224(%rax,%r11,8), %xmm4         /* s4 */

    /* Store s0..s4 to stack for later use */
    vmovsd  %xmm0, -16(%rbp)
    vmovsd  %xmm1, -24(%rbp)
    vmovsd  %xmm2, -32(%rbp)
    vmovsd  %xmm3, -40(%rbp)
    vmovsd  %xmm4, -48(%rbp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5                    /* 2*s0 */
    /* Actually compute s0-2s1+s2 */
    movapd  %xmm0, %xmm7
    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8                    /* 2*s1 */
    subsd   %xmm8, %xmm7                    /* s0-2s1 */
    addsd   %xmm2, %xmm7                    /* s0-2s1+s2 */
    mulsd   %xmm7, %xmm7                    /* square */
    mulsd   .LC0(%rip), %xmm7               /* 13/12 * square */

    /* Now compute s0-4s1+3s2 */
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

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    addsd   %xmm2, %xmm9                    /* 2*s2 */
    subsd   %xmm9, %xmm8                    /* s1-2s2 */
    addsd   %xmm3, %xmm8                    /* s1-2s2+s3 */
    mulsd   %xmm8, %xmm8                    /* square */
    mulsd   .LC0(%rip), %xmm8               /* 13/12 * square */

    movapd  %xmm1, %xmm9
    subsd   %xmm3, %xmm9                    /* s1-s3 */
    mulsd   %xmm9, %xmm9
    mulsd   .LC1(%rip), %xmm9
    addsd   %xmm9, %xmm8                    /* b2 in xmm8 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3*s2-4s3+s4)^2 */
    movapd  %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    addsd   %xmm3, %xmm10                   /* 2*s3 */
    subsd   %xmm10, %xmm9                   /* s2-2s3 */
    addsd   %xmm4, %xmm9                    /* s2-2s3+s4 */
    mulsd   %xmm9, %xmm9
    mulsd   .LC0(%rip), %xmm9               /* 13/12 * square */

    /* Compute 3*s2-4*s3+s4 */
    movapd  %xmm2, %xmm10
    movapd  %xmm2, %xmm11
    addsd   %xmm11, %xmm10                  /* 2*s2 */
    addsd   %xmm11, %xmm10                  /* 3*s2 */
    movapd  %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11                   /* 4*s3 */
    subsd   %xmm11, %xmm10                  /* 3*s2-4*s3 */
    addsd   %xmm4, %xmm10                   /* 3*s2-4*s3+s4 */
    mulsd   %xmm10, %xmm10
    mulsd   .LC1(%rip), %xmm10
    addsd   %xmm10, %xmm9                   /* b3 in xmm9 */

    /* tau = |b1 - b3| */
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10                   /* b1-b3 */
    andpd   .Labs_mask(%rip), %xmm10        /* absolute value */

    /* ck = 1 + tau / (bk + 1e-36) */
    /* c1 */
    movapd  %xmm7, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b1 + eps */
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12                  /* tau / (b1+eps) */
    addsd   .LC2(%rip), %xmm12              /* c1 in xmm12 */

    /* c2 */
    movapd  %xmm8, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b2 + eps */
    movapd  %xmm10, %xmm13
    divsd   %xmm11, %xmm13                  /* tau / (b2+eps) */
    addsd   .LC2(%rip), %xmm13              /* c2 in xmm13 */

    /* c3 */
    movapd  %xmm9, %xmm11
    addsd   .LC3(%rip), %xmm11              /* b3 + eps */
    movapd  %xmm10, %xmm0
    divsd   %xmm11, %xmm0                   /* tau / (b3+eps) */
    addsd   .LC2(%rip), %xmm0               /* c3 in xmm0 */

    /* Right face: d = 0.1, 0.6, 0.3 */
    movapd  %xmm12, %xmm1
    mulsd   .LC4(%rip), %xmm1               /* a1 = 0.1*c1 */
    movapd  %xmm13, %xmm2
    mulsd   .LC5(%rip), %xmm2               /* a2 = 0.6*c2 */
    movapd  %xmm0, %xmm3
    mulsd   .LC6(%rip), %xmm3               /* a3 = 0.3*c3 */

    movapd  %xmm1, %xmm4
    addsd   %xmm2, %xmm4                    /* a1+a2 */
    addsd   %xmm3, %xmm4                    /* sum */

    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                    /* w1 */
    movapd  %xmm2, %xmm6
    divsd   %xmm4, %xmm6                    /* w2 */
    movapd  %xmm3, %xmm7
    divsd   %xmm4, %xmm7                    /* w3 */

    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3 - s4)/6 */
    /* Load s0..s4 from stack */
    movsd   -16(%rbp), %xmm8                /* s0 */
    movsd   -24(%rbp), %xmm9                /* s1 */
    movsd   -32(%rbp), %xmm10               /* s2 */
    movsd   -40(%rbp), %xmm11               /* s3 */
    movsd   -48(%rbp), %xmm12               /* s4 */

    /* term1: (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm8, %xmm13
    addsd   %xmm8, %xmm13                   /* 2*s0 */
    movapd  %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm9, %xmm14                   /* 7*s1 */
    subsd   %xmm14, %xmm13                  /* 2*s0 - 7*s1 */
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
    addsd   %xmm10, %xmm14                  /* 11*s2 */
    addsd   %xmm14, %xmm13                  /* 2*s0 - 7*s1 + 11*s2 */
    mulsd   .LC7(%rip), %xmm13              /* /6 */
    mulsd   %xmm5, %xmm13                   /* w1 * ... */

    /* term2: (-s1 + 5*s2 + 2*s3)/6 */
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
    addsd   %xmm14, %xmm15                  /* -s1+5*s2+2*s3 */
    mulsd   .LC7(%rip), %xmm15              /* /6 */
    mulsd   %xmm6, %xmm15                   /* w2 * ... */
    addsd   %xmm15, %xmm13                  /* accumulate r */

    /* term3: (2*s2 + 5*s3 - s4)/6 */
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
    mulsd   %xmm7, %xmm14                   /* w3 * ... */
    addsd   %xmm14, %xmm13                  /* r in xmm13 */

    /* Store r for later */
    vmovsd  %xmm13, -56(%rbp)

    /* Left face: d = 0.3, 0.6, 0.1 */
    movapd  %xmm12, %xmm1                   /* c1 (we lost c1; need to reload) */
    /* We need c1, c2, c3 again. We saved them in xmm12, xmm13, xmm0 but xmm12 got overwritten.
       Let's recompute or save earlier. */
    /* Recompute c1, c2, c3 from stored b1, b2, b3 */
    /* We still have b1 in xmm7, b2 in xmm8, b3 in xmm9, tau in xmm10 */
    movapd  %xmm10, %xmm11
    movapd  %xmm7, %xmm12
    addsd   .LC3(%rip), %xmm12
    divsd   %xmm12, %xmm11                  /* tau/(b1+eps) */
    addsd   .LC2(%rip), %xmm11              /* c1 */

    movapd  %xmm10, %xmm12
    movapd  %xmm8, %xmm13
    addsd   .LC3(%rip), %xmm13
    divsd   %xmm13, %xmm12                  /* tau/(b2+eps) */
    addsd   .LC2(%rip), %xmm12              /* c2 */

    movapd  %xmm10, %xmm13
    movapd  %xmm9, %xmm14
    addsd   .LC3(%rip), %xmm14
    divsd   %xmm14, %xmm13                  /* tau/(b3+eps) */
    addsd   .LC2(%rip), %xmm13              /* c3 */

    /* Left weights: d = 0.3, 0.6, 0.1 */
    movapd  %xmm11, %xmm1
    mulsd   .LC6(%rip), %xmm1               /* 0.3*c1 */
    movapd  %xmm12, %xmm2
    mulsd   .LC5(%rip), %xmm2               /* 0.6*c2 */
    movapd  %xmm13, %xmm3
    mulsd   .LC4(%rip), %xmm3               /* 0.1*c3 */

    movapd  %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    addsd   %xmm3, %xmm4                    /* sum */

    movapd  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                    /* w1_left */
    movapd  %xmm2, %xmm6
    divsd   %xmm4, %xmm6                    /* w2_left */
    movapd  %xmm3, %xmm7
    divsd   %xmm4, %xmm7                    /* w3_left */

    /* l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    movsd   -16(%rbp), %xmm8                /* s0 */
    movsd   -24(%rbp), %xmm9                /* s1 */
    movsd   -32(%rbp), %xmm10               /* s2 */
    movsd   -40(%rbp), %xmm11               /* s3 */
    movsd   -48(%rbp), %xmm12               /* s4 */

    /* term1: (-s0 + 5*s1 + 2*s2)/6 */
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
    addsd   %xmm14, %xmm15
    mulsd   .LC7(%rip), %xmm15
    mulsd   %xmm5, %xmm15                   /* w1 * ... */

    /* term2: (2*s1 + 5*s2 - s3)/6 */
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
    mulsd   .LC7(%rip), %xmm14
    mulsd   %xmm6, %xmm14                   /* w2 * ... */
    addsd   %xmm14, %xmm15                  /* accumulate l */

    /* term3: (11*s2 - 7*s3 + 2*s4)/6 */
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
    addsd   %xmm10, %xmm14                  /* 11*s2 */
    movapd  %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm13                  /* 7*s3 */
    subsd   %xmm13, %xmm14
    movapd  %xmm12, %xmm13
    addsd   %xmm12, %xmm13                  /* 2*s4 */
    addsd   %xmm13, %xmm14
    mulsd   .LC7(%rip), %xmm14
    mulsd   %xmm7, %xmm14                   /* w3 * ... */
    addsd   %xmm14, %xmm15                  /* l in xmm15 */

    /* Load original s2 from stack */
    movsd   -32(%rbp), %xmm10               /* s2 */

    /* f*r + (1-f)*s2 */
    movsd   -56(%rbp), %xmm13               /* r */
    movapd  %xmm13, %xmm14
    mulsd   %xmm13, %xmm14                  /* f*r (using xmm13 for f? No, f is in xmm13? No, f is in xmm13? We have f in xmm13? Let's check) */
    /* f is in xmm13 from earlier? Actually f was loaded into xmm13 at start of i. But we used xmm13 for r now. Need to reload f. */
    movsd   (%rdx,%r9,8), %xmm13            /* reload f */
    movapd  %xmm13, %xmm0
    mulsd   %xmm0, %xmm0                    /* f*r? No, we need r first. */
    /* Reload r */
    movsd   -56(%rbp), %xmm0                /* r */
    mulsd   %xmm13, %xmm0                   /* f*r */
    movapd  .LC2(%rip), %xmm1
    subsd   %xmm13, %xmm1                   /* 1-f */
    mulsd   %xmm10, %xmm1                   /* (1-f)*s2 */
    addsd   %xmm1, %xmm0                    /* new r in xmm0 */

    /* f*l + (1-f)*s2 */
    mulsd   %xmm13, %xmm15                  /* f*l */
    movapd  .LC2(%rip), %xmm1
    subsd   %xmm13, %xmm1                   /* 1-f */
    mulsd   %xmm10, %xmm1                   /* (1-f)*s2 */
    addsd   %xmm1, %xmm15                   /* new l in xmm15 */

    /* Check sign condition: (r - s2) * (s2 - l) <= 0 */
    movapd  %xmm0, %xmm1
    subsd   %xmm10, %xmm1                   /* r - s2 */
    movapd  %xmm10, %xmm2
    subsd   %xmm15, %xmm2                   /* s2 - l */
    mulsd   %xmm2, %xmm1                    /* product */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    ja      .Lno_clamp
    /* clamp: r = s2, l = s2 */
    movapd  %xmm10, %xmm0
    movapd  %xmm10, %xmm15
.Lno_clamp:

    /* Store to qp and qm for this v */
    movq    %r8, %rax
    movq    %rcx, %rbx
    imulq   $7, %r9, %r10
    addq    %r10, %rax                      /* qp + 7*i */
    addq    %r10, %rbx                      /* qm + 7*i */
    movsd   %xmm0, (%rax,%r11,8)            /* qp[7i+v] = r */
    movsd   %xmm15, (%rbx,%r11,8)           /* qm[7i+v] = l */

    /* next v */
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

    /* next i */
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
    .size   spark_weno, .-spark_weno
