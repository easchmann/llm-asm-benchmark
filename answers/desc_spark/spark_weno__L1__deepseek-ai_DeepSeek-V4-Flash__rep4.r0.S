/* spark_weno: WENO reconstruction for 7 variables per cell */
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

    /* Save smalldens and smallpres (in xmm0, xmm1) are in caller; keep in xmm14/xmm15 */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* Zero loop counter "i" in r9 */
    xorl    %r9d, %r9d

.Lloop_i:
    cmpq    %rdi, %r9                      /* i < n */
    jge     .Lloop_i_end

    /* Load flat value f = flat[i] */
    vmovsd  (%rdx,%r9,8), %xmm13           /* f = flat[i] */
    vmovapd %xmm13, %xmm2                  /* copy for later */

    /* Need q index offset: cell i maps to q[7*(i+2) + v] */
    leaq    14(%rsi,%r9,8), %r10           /* r10 = q + 7*(i+2)*8 -> q + 8*(7*i+14) */
    /* We'll advance by 8*7 per variable */

    /* For v = 0..6 */
    xorl    %r11d, %r11d                   /* v = 0 */

.Lloop_v:
    cmpl    $7, %r11d
    jge     .Lloop_v_end

    /* Load s0..s4 from q for this cell */
    /* s0 = q[(i-2)+2][v] = q[7*i + v]      (since i-2+2=i) */
    /* s1 = q[(i-1)+2][v] = q[7*(i+1)+v] */
    /* s2 = q[i+2][v]     = q[7*(i+2)+v] */
    /* s3 = q[(i+1)+2][v] = q[7*(i+3)+v] */
    /* s4 = q[(i+2)+2][v] = q[7*(i+4)+v] */

    movq    %r10, %rax
    subq    $112, %rax                      /* 14*8 back to i-2 cell (s0) */
    vmovsd  (%rax,%r11,8), %xmm0            /* s0 */
    addq    $56, %rax
    vmovsd  (%rax,%r11,8), %xmm1            /* s1 */
    addq    $56, %rax
    vmovsd  (%rax,%r11,8), %xmm2            /* s2 */
    addq    $56, %rax
    vmovsd  (%rax,%r11,8), %xmm3            /* s3 */
    addq    $56, %rax
    vmovsd  (%rax,%r11,8), %xmm4            /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    vmovsd  %xmm0, %xmm5
    vaddsd  %xmm0, %xmm0, %xmm6             /* 2*s0? We'll compute separately */
    vsubsd  %xmm1, %xmm0, %xmm7             /* s0 - s1 */
    vsubsd  %xmm1, %xmm7, %xmm7             /* s0 - 2*s1 */
    vaddsd  %xmm2, %xmm7, %xmm7             /* s0 - 2*s1 + s2 */
    vmovsd  .LC0(%rip), %xmm8               /* 13/12 */
    vmulsd  %xmm7, %xmm7, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9             /* 13/12 * term^2 */

    vmovsd  %xmm0, %xmm7
    vaddsd  %xmm1, %xmm1, %xmm10            /* 2*s1 */
    vaddsd  %xmm1, %xmm10, %xmm10           /* 4*s1 */
    vsubsd  %xmm10, %xmm0, %xmm7            /* s0 - 4*s1 */
    vmovsd  %xmm2, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10           /* 2*s2 */
    vaddsd  %xmm2, %xmm10, %xmm10           /* 3*s2 */
    vaddsd  %xmm10, %xmm7, %xmm7            /* s0 - 4*s1 + 3*s2 */
    vmovsd  .LC1(%rip), %xmm8               /* 1/4 */
    vmulsd  %xmm7, %xmm7, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9            /* b1 in xmm9 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    vmovsd  %xmm1, %xmm7
    vaddsd  %xmm2, %xmm2, %xmm10
    vsubsd  %xmm10, %xmm1, %xmm7            /* s1 - 2*s2 */
    vaddsd  %xmm3, %xmm7, %xmm7             /* s1 - 2*s2 + s3 */
    vmulsd  %xmm7, %xmm7, %xmm10
    vmovsd  .LC0(%rip), %xmm8
    vmulsd  %xmm8, %xmm10, %xmm10
    vmovsd  %xmm1, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7             /* s1 - s3 */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmovsd  .LC1(%rip), %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm10, %xmm7, %xmm10           /* b2 in xmm10 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vmovsd  %xmm2, %xmm7
    vaddsd  %xmm3, %xmm3, %xmm11
    vsubsd  %xmm11, %xmm2, %xmm7            /* s2 - 2*s3 */
    vaddsd  %xmm4, %xmm7, %xmm7             /* s2 - 2*s3 + s4 */
    vmulsd  %xmm7, %xmm7, %xmm11
    vmovsd  .LC0(%rip), %xmm8
    vmulsd  %xmm8, %xmm11, %xmm11

    vmovsd  %xmm2, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7             /* 3*s2 */
    vmovsd  %xmm3, %xmm0
    vaddsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm0, %xmm0             /* 4*s3 */
    vsubsd  %xmm0, %xmm7, %xmm7             /* 3*s2 - 4*s3 */
    vaddsd  %xmm4, %xmm7, %xmm7             /* + s4 */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmovsd  .LC1(%rip), %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm11, %xmm7, %xmm11           /* b3 in xmm11 */

    /* tau = |b1 - b3| */
    vmovsd  %xmm9, %xmm7
    vsubsd  %xmm11, %xmm7, %xmm7
    vandpd  .Labs_mask(%rip), %xmm7, %xmm7  /* absolute value */

    /* ck = 1 + tau / (bk + 1e-36) */
    vmovsd  .LC2(%rip), %xmm12              /* 1.0 */
    vmovsd  .LC3(%rip), %xmm13              /* 1e-36 */

    /* c1 */
    vaddsd  %xmm13, %xmm9, %xmm8            /* b1 + eps */
    vdivsd  %xmm8, %xmm7, %xmm8             /* tau / (b1+eps) */
    vaddsd  %xmm12, %xmm8, %xmm8            /* 1 + ... = c1 */
    /* c2 */
    vaddsd  %xmm13, %xmm10, %xmm9
    vdivsd  %xmm9, %xmm7, %xmm9
    vaddsd  %xmm12, %xmm9, %xmm9            /* c2 */
    /* c3 */
    vaddsd  %xmm13, %xmm11, %xmm10
    vdivsd  %xmm10, %xmm7, %xmm10
    vaddsd  %xmm12, %xmm10, %xmm10          /* c3 */

    /* Right face: d = 0.1, 0.6, 0.3 */
    vmovsd  .LC4(%rip), %xmm3               /* 0.1 */
    vmovsd  .LC5(%rip), %xmm4               /* 0.6 */
    vmovsd  .LC6(%rip), %xmm5               /* 0.3 */

    vmulsd  %xmm8, %xmm3, %xmm0             /* a1 = 0.1*c1 */
    vmulsd  %xmm9, %xmm4, %xmm1             /* a2 = 0.6*c2 */
    vmulsd  %xmm10,%xmm5, %xmm2             /* a3 = 0.3*c3 */
    vaddsd  %xmm1, %xmm0, %xmm6             /* a1+a2 */
    vaddsd  %xmm2, %xmm6, %xmm6             /* sum */

    vdivsd  %xmm6, %xmm0, %xmm0             /* w1 */
    vdivsd  %xmm6, %xmm1, %xmm1             /* w2 */
    vdivsd  %xmm6, %xmm2, %xmm2             /* w3 */

    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3 - s4)/6 */
    vmovsd  %xmm0, %xmm11                   /* keep w1 */
    vmovsd  %xmm1, %xmm12                   /* w2 */
    vmovsd  %xmm2, %xmm13                   /* w3 */

    /* term1 */
    vmovsd  %xmm0, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7             /* 2*s0? no, 2*w1? Actually compute coefficients via s0 etc */
    /* compute (2*s0 -7*s1 + 11*s2) */
    vmovsd  %xmm0, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7             /* 2*s0 (but s0 overwritten) We'll use saved s0,s1,s2 */
    vmovsd  %xmm0, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7             /* 2*s0 (but use xmm0 still has s0) */
    /* Better: restore s0.... allocated on stack? Let's store s0..s4 on stack for now. */
    /* We'll save s0..s4 in stack memory: */
    vmovsd  %xmm0, -16(%rbp)  /* s0 */
    vmovsd  %xmm1, -24(%rbp)  /* s1 */
    vmovsd  %xmm2, -32(%rbp)  /* s2 */
    vmovsd  %xmm3, -40(%rbp)  /* s3 */
    vmovsd  %xmm4, -48(%rbp)  /* s4 */
    /* reload s0,s1,s2 */
    vmovsd  -16(%rbp), %xmm0
    vmovsd  -24(%rbp), %xmm1
    vmovsd  -32(%rbp), %xmm2
    vmovsd  -40(%rbp), %xmm3
    vmovsd  -48(%rbp), %xmm4

    vmovsd  %xmm0, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7             /* 2*s0 */
    vmovsd  %xmm1, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm1, %xmm8, %xmm8             /* 7*s1 */
    vsubsd  %xmm8, %xmm7, %xmm7             /* 2*s0 -7*s1 */
    vmovsd  %xmm2, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8             /* 11*s2 */
    vaddsd  %xmm8, %xmm7, %xmm7             /* + 11*s2 */
    vmovsd  .LC7(%rip), %xmm8               /* 1/6 */
    vmulsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7            /* w1 * ... */

    /* term2: (-s1 + 5*s2 + 2*s3)/6 */
    vmovsd  %xmm1, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vsubsd  %xmm9, %xmm10, %xmm9            /* -s1 */
    vmovsd  %xmm2, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10           /* 5*s2 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm3, %xmm10
    vaddsd  %xmm3, %xmm10, %xmm10           /* 2*s3 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm12, %xmm9, %xmm9            /* w2 * ... */

    /* term3: (2*s2 + 5*s3 - s4)/6 */
    vmovsd  %xmm2, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10           /* 2*s2 */
    vmovsd  %xmm3, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0             /* 5*s3 */
    vaddsd  %xmm0, %xmm10, %xmm10
    vsubsd  %xmm4, %xmm10, %xmm10           /* -s4 */
    vmulsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10          /* w3*... */

    vaddsd  %xmm9, %xmm7, %xmm7             /* sum all */
    vaddsd  %xmm10,%xmm7, %xmm7             /* r */

    /* Left face: d = 0.3,0.6,0.1 */
    /* We can reuse w computations but with different d */
    vmovsd  .LC6(%rip), %xmm3               /* 0.3 */
    vmovsd  .LC5(%rip), %xmm4               /* 0.6 */
    vmovsd  .LC4(%rip), %xmm5               /* 0.1 */
    vmulsd  %xmm8, %xmm3, %xmm0             /* use xmm8 currently 1/6?? Careful */
    /* Actually store current r, then recompute left weights */
    vmovsd  %xmm7, -56(%rbp)               /* save r (will need later) */

    /* recompute a1,a2,a3 for left */
    vmovsd  -16(%rbp), %xmm0                /* s0.. etc can be reloaded if needed but not used here */
    /* Just use previously stored c1,c2,c3 in xmm8, xmm9, xmm10 */
    /* a1 = 0.3*c1, a2=0.6*c2, a3=0.1*c3 */
    vmovsd  -16(%rbp), %xmm0                /* spare */
    /* we will use xmm8 as c1, but we still have c1 in xmm8, c2 in xmm9, c3 in xmm10 */
    vmovsd  .LC6(%rip), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0             /* 0.3*c1 */
    vmovsd  .LC5(%rip), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1             /* 0.6*c2 */
    vmovsd  .LC4(%rip), %xmm2
    vmulsd  %xmm10,%xmm2, %xmm2             /* 0.1*c3 */
    vaddsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3             /* sum */
    vdivsd  %xmm3, %xmm0, %xmm0             /* w1_left */
    vdivsd  %xmm3, %xmm1, %xmm1
    vdivsd  %xmm3, %xmm2, %xmm2

    /* l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    vmovsd  -16(%rbp), %xmm4                /* s0 */
    vmovsd  -24(%rbp), %xmm5                /* s1 */
    vmovsd  -32(%rbp), %xmm6                /* s2 */
    vmovsd  -40(%rbp), %xmm7                /* s3 */
    vmovsd  -48(%rbp), %xmm8                /* s4 */

    /* term1: -s0+5s1+2s2 */
    vxorpd  %xmm9, %xmm9, %xmm9
    vsubsd  %xmm4, %xmm9, %xmm9             /* -s0 */
    vmovsd  %xmm5, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10           /* 5*s1 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  %xmm6, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10           /* 2*s2 */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .LC7(%rip), %xmm10
    vmulsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9             /* w1 * ... */

    /* term2: 2*s1 + 5*s2 - s3 */
    vmovsd  %xmm5, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vmovsd  %xmm6, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11           /* 5*s2 */
    vaddsd  %xmm11, %xmm10, %xmm10
    vsubsd  %xmm7, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm0           /* use 1/6 later */
    vmulsd  .LC7(%rip), %xmm10, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10           /* w2*... */

    /* term3: 11*s2 - 7*s3 + 2*s4 */
    vmovsd  %xmm6, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11          /* 11*s2 */
    vmovsd  %xmm7, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12           /* 7*s3 */
    vsubsd  %xmm12, %xmm11, %xmm11
    vmovsd  %xmm8, %xmm12
    vaddsd  %xmm8, %xmm12, %xmm12           /* 2*s4 */
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  .LC7(%rip), %xmm11, %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11           /* w3*... */

    vaddsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9            /* l */

    /* f*r + (1-f)*s2 */
    vmovsd  -56(%rbp), %xmm7                /* r */
    vmovsd  %xmm13, %xmm10                  /* f */
    vmulsd  %xmm7, %xmm10, %xmm7            /* f*r */
    vmovsd  .LC2(%rip), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm11          /* 1-f */
    vmulsd  %xmm6, %xmm11, %xmm11           /* (1-f)*s2 */
    vaddsd  %xmm11, %xmm7, %xmm7            /* new r */

    /* f*l + (1-f)*s2 */
    vmulsd  %xmm9, %xmm10, %xmm9
    vmovsd  .LC2(%rip), %xmm11
    vsubsd  %xmm10, %xmm11, %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9            /* new l */

    /* Check sign condition */
    vmovsd  %xmm7, %xmm10                   /* r */
    vsubsd  %xmm6, %xmm10, %xmm10           /* r - s2 */
    vmovsd  %xmm6, %xmm11
    vsubsd  %xmm9, %xmm11, %xmm11           /* s2 - l */
    vmulsd  %xmm11, %xmm10, %xmm10
    vmovsd  .LC8(%rip), %xmm11              /* 0.0 */
    vcomisd %xmm11, %xmm10
    jbe     .Lno_clamp
    /* clamp: r = s2, l = s2 */
    vmovsd  %xmm6, %xmm7
    vmovsd  %xmm6, %xmm9
.Lno_clamp:

    /* store to qp, qm */
    movq    %r8, %rax
    movq    %rcx, %rbx
    imulq   $7, %r9, %r10
    addq    %r10, %rax                      /* qp + 7*i */
    addq    %r10, %rbx                      /* qm + 7*i */
    vmovsd  %xmm7, (%rax,%r11,8)            /* qp[7i+v] = r */
    vmovsd  %xmm9, (%rbx,%r11,8)            /* qm[7i+v] = l */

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
    vmovsd  (%rax), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    vmovsd  (%rbx), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    /* pressure clamp (index 4) */
    vmovsd  32(%rax), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rax)
    vmovsd  32(%rbx), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rbx)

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
.LC8:  .double 0.0
.Labs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF  /* for SSE but we use andpd */
    .size   spark_weno, .-spark_weno
