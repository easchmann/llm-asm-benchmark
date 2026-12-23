/* spark_weno.S - WENO reconstruction for 7 variables per cell */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention */

.section .rodata
.align 32
/* Constants for vector part (64-bit values, broadcasted) */
c13_12:     .double 1.0833333333333333   /* 13/12 */
c1_4:       .double 0.25                 /* 1/4 */
c1_6:       .double 0.16666666666666666  /* 1/6 */
eps:        .double 1e-36
one:        .double 1.0
two:        .double 2.0
three:      .double 3.0
four:       .double 4.0
five:       .double 5.0
seven:      .double 7.0
eleven:     .double 11.0
d1_right:   .double 0.1
d2_right:   .double 0.6
d3_right:   .double 0.3
d1_left:    .double 0.3
d2_left:    .double 0.6
d3_left:    .double 0.1

/* Masks for absolute value and zero */
.align 32
abs_mask256:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
zero256:
    .quad 0
    .quad 0
    .quad 0
    .quad 0

.align 16
abs_mask128:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
zero128:
    .quad 0
    .quad 0

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    /* Save callee-saved general registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save callee-saved vector registers (ymm6-ymm15) */
    subq    $320, %rsp
    vmovapd %ymm6,  0(%rsp)
    vmovapd %ymm7,  32(%rsp)
    vmovapd %ymm8,  64(%rsp)
    vmovapd %ymm9,  96(%rsp)
    vmovapd %ymm10, 128(%rsp)
    vmovapd %ymm11, 160(%rsp)
    vmovapd %ymm12, 192(%rsp)
    vmovapd %ymm13, 224(%rsp)
    vmovapd %ymm14, 256(%rsp)
    vmovapd %ymm15, 288(%rsp)

    /* Arguments:
       rdi = n (long)
       rsi = q (const double*)
       rdx = flat (const double*)
       xmm0 = smalldens (double)
       xmm1 = smallpres (double)
       r8  = qm (double*)
       r9  = qp (double*)
    */

    /* Initialize pointers */
    movq    %rsi, %r10          /* q_ptr = q (points to cell -2 for i=0) */
    movq    %rdx, %r11          /* flat_ptr = flat */
    movq    %r8,  %r12          /* qm_ptr = qm */
    movq    %r9,  %r13          /* qp_ptr = qp */
    movq    %rdi, %rcx          /* rcx = n (loop counter) */

    /* Load constants into ymm registers (ymm6-ymm10) */
    vbroadcastsd c13_12(%rip), %ymm6
    vbroadcastsd c1_4(%rip),   %ymm7
    vbroadcastsd c1_6(%rip),   %ymm8
    vbroadcastsd eps(%rip),    %ymm9
    vbroadcastsd one(%rip),    %ymm10

    /* Main loop over cells */
.loop_cell:
    testq   %rcx, %rcx
    jz      .end_loop

    /* ---- Vector part for variables v=0..3 (4 doubles per ymm) ---- */
    /* Load s0..s4 (5 cells, 4 variables each) */
    vmovupd (%r10),           %ymm0        /* s0 */
    vmovupd 56(%r10),         %ymm1        /* s1 */
    vmovupd 112(%r10),        %ymm2        /* s2 */
    vmovupd 168(%r10),        %ymm3        /* s3 */
    vmovupd 224(%r10),        %ymm4        /* s4 */

    /* Load flat[i] and broadcast */
    vmovsd  (%r11), %xmm5
    vbroadcastsd %xmm5, %ymm5               /* f */

    /* Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vbroadcastsd two(%rip), %ymm11
    vmulpd   %ymm1, %ymm11, %ymm11          /* 2*s1 */
    vsubpd   %ymm11, %ymm0, %ymm11          /* s0 - 2*s1 */
    vaddpd   %ymm2, %ymm11, %ymm11          /* t1 = s0-2*s1+s2 */

    vbroadcastsd four(%rip), %ymm12
    vmulpd   %ymm1, %ymm12, %ymm12          /* 4*s1 */
    vsubpd   %ymm12, %ymm0, %ymm12          /* s0 - 4*s1 */
    vbroadcastsd three(%rip), %ymm13
    vmulpd   %ymm2, %ymm13, %ymm13          /* 3*s2 */
    vaddpd   %ymm13, %ymm12, %ymm12         /* t2 = s0-4*s1+3*s2 */

    vmulpd   %ymm11, %ymm11, %ymm11         /* t1^2 */
    vmulpd   %ymm12, %ymm12, %ymm12         /* t2^2 */
    vmulpd   %ymm6, %ymm11, %ymm11          /* c13_12 * t1^2 */
    vmulpd   %ymm7, %ymm12, %ymm12          /* c1_4 * t2^2 */
    vaddpd   %ymm12, %ymm11, %ymm11         /* b1 in ymm11 */

    /* Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vbroadcastsd two(%rip), %ymm12
    vmulpd   %ymm2, %ymm12, %ymm12          /* 2*s2 */
    vsubpd   %ymm12, %ymm1, %ymm12          /* s1 - 2*s2 */
    vaddpd   %ymm3, %ymm12, %ymm12          /* t1 */

    vsubpd   %ymm3, %ymm1, %ymm13           /* t2 = s1 - s3 */

    vmulpd   %ymm12, %ymm12, %ymm12
    vmulpd   %ymm13, %ymm13, %ymm13
    vmulpd   %ymm6, %ymm12, %ymm12
    vmulpd   %ymm7, %ymm13, %ymm13
    vaddpd   %ymm13, %ymm12, %ymm12         /* b2 in ymm12 */

    /* Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vbroadcastsd two(%rip), %ymm13
    vmulpd   %ymm3, %ymm13, %ymm13          /* 2*s3 */
    vsubpd   %ymm13, %ymm2, %ymm13          /* s2 - 2*s3 */
    vaddpd   %ymm4, %ymm13, %ymm13          /* t1 */

    vbroadcastsd three(%rip), %ymm14
    vmulpd   %ymm2, %ymm14, %ymm14          /* 3*s2 */
    vbroadcastsd four(%rip), %ymm15
    vmulpd   %ymm3, %ymm15, %ymm15          /* 4*s3 */
    vsubpd   %ymm15, %ymm14, %ymm14         /* 3*s2 - 4*s3 */
    vaddpd   %ymm4, %ymm14, %ymm14          /* t2 */

    vmulpd   %ymm13, %ymm13, %ymm13
    vmulpd   %ymm14, %ymm14, %ymm14
    vmulpd   %ymm6, %ymm13, %ymm13
    vmulpd   %ymm7, %ymm14, %ymm14
    vaddpd   %ymm14, %ymm13, %ymm13         /* b3 in ymm13 */

    /* tau = |b1 - b3| */
    vsubpd   %ymm13, %ymm11, %ymm14
    vandpd   abs_mask256(%rip), %ymm14, %ymm14   /* tau in ymm14 */

    /* c1 = 1 + tau/(b1+eps) */
    vaddpd   %ymm9, %ymm11, %ymm15          /* b1+eps */
    vdivpd   %ymm15, %ymm14, %ymm15
    vaddpd   %ymm10, %ymm15, %ymm15         /* c1 in ymm15 */

    /* c2 = 1 + tau/(b2+eps) */
    vaddpd   %ymm9, %ymm12, %ymm11          /* b2+eps (reuse ymm11) */
    vdivpd   %ymm11, %ymm14, %ymm11
    vaddpd   %ymm10, %ymm11, %ymm11         /* c2 in ymm11 */

    /* c3 = 1 + tau/(b3+eps) */
    vaddpd   %ymm9, %ymm13, %ymm12          /* b3+eps (reuse ymm12) */
    vdivpd   %ymm12, %ymm14, %ymm12
    vaddpd   %ymm10, %ymm12, %ymm12         /* c3 in ymm12 */

    /* Save c1,c2,c3 in ymm6,7,13 (overwrite constants no longer needed) */
    vmovapd  %ymm15, %ymm6                  /* c1 */
    vmovapd  %ymm11, %ymm7                  /* c2 */
    /* c3 remains in ymm12 */

    /* ---- Right face reconstruction ---- */
    /* a1 = d1_right * c1, a2 = d2_right * c2, a3 = d3_right * c3 */
    vbroadcastsd d1_right(%rip), %ymm11
    vmulpd   %ymm6, %ymm11, %ymm11          /* a1 */
    vbroadcastsd d2_right(%rip), %ymm13
    vmulpd   %ymm7, %ymm13, %ymm13          /* a2 */
    vbroadcastsd d3_right(%rip), %ymm14
    vmulpd   %ymm12, %ymm14, %ymm14         /* a3 */

    vaddpd   %ymm13, %ymm11, %ymm15         /* a1+a2 */
    vaddpd   %ymm14, %ymm15, %ymm15         /* sum_a in ymm15 */

    vdivpd   %ymm15, %ymm11, %ymm11         /* w1 */
    vdivpd   %ymm15, %ymm13, %ymm13         /* w2 */
    vdivpd   %ymm15, %ymm14, %ymm14         /* w3 */

    /* Compute r = w1*term1 + w2*term2 + w3*term3 */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 */
    vbroadcastsd two(%rip), %ymm15
    vmulpd   %ymm0, %ymm15, %ymm15          /* 2*s0 */
    vbroadcastsd seven(%rip), %ymm0
    vmulpd   %ymm1, %ymm0, %ymm0            /* 7*s1 */
    vsubpd   %ymm0, %ymm15, %ymm15
    vbroadcastsd eleven(%rip), %ymm0
    vmulpd   %ymm2, %ymm0, %ymm0            /* 11*s2 */
    vaddpd   %ymm0, %ymm15, %ymm15
    vmulpd   %ymm8, %ymm15, %ymm15          /* term1 * c1_6 */
    vmulpd   %ymm11, %ymm15, %ymm15         /* w1*term1 */

    /* term2 = (-s1 +5*s2 +2*s3)/6 */
    vxorpd   %ymm0, %ymm0, %ymm0
    vsubpd   %ymm1, %ymm0, %ymm0            /* -s1 */
    vbroadcastsd five(%rip), %ymm1
    vmulpd   %ymm2, %ymm1, %ymm1            /* 5*s2 */
    vaddpd   %ymm1, %ymm0, %ymm0
    vbroadcastsd two(%rip), %ymm1
    vmulpd   %ymm3, %ymm1, %ymm1            /* 2*s3 */
    vaddpd   %ymm1, %ymm0, %ymm0
    vmulpd   %ymm8, %ymm0, %ymm0            /* term2 * c1_6 */
    vmulpd   %ymm13, %ymm0, %ymm0           /* w2*term2 */
    vaddpd   %ymm0, %ymm15, %ymm15

    /* term3 = (2*s2 +5*s3 -s4)/6 */
    vbroadcastsd two(%rip), %ymm0
    vmulpd   %ymm2, %ymm0, %ymm0            /* 2*s2 */
    vbroadcastsd five(%rip), %ymm1
    vmulpd   %ymm3, %ymm1, %ymm1            /* 5*s3 */
    vaddpd   %ymm1, %ymm0, %ymm0
    vsubpd   %ymm4, %ymm0, %ymm0            /* -s4 */
    vmulpd   %ymm8, %ymm0, %ymm0            /* term3 * c1_6 */
    vmulpd   %ymm14, %ymm0, %ymm0           /* w3*term3 */
    vaddpd   %ymm0, %ymm15, %ymm15          /* r in ymm15 */

    /* ---- Left face reconstruction ---- */
    /* a1 = d1_left * c1, a2 = d2_left * c2, a3 = d3_left * c3 */
    vbroadcastsd d1_left(%rip), %ymm11
    vmulpd   %ymm6, %ymm11, %ymm11          /* a1 */
    vbroadcastsd d2_left(%rip), %ymm13
    vmulpd   %ymm7, %ymm13, %ymm13          /* a2 */
    vbroadcastsd d3_left(%rip), %ymm14
    vmulpd   %ymm12, %ymm14, %ymm14         /* a3 */

    vaddpd   %ymm13, %ymm11, %ymm0          /* a1+a2 */
    vaddpd   %ymm14, %ymm0, %ymm0           /* sum_a in ymm0 */

    vdivpd   %ymm0, %ymm11, %ymm11          /* w1 */
    vdivpd   %ymm0, %ymm13, %ymm13          /* w2 */
    vdivpd   %ymm0, %ymm14, %ymm14          /* w3 */

    /* Save r in ymm10 */
    vmovapd  %ymm15, %ymm10

    /* Compute l = w1*term1 + w2*term2 + w3*term3 */
    /* term1 = (-s0 +5*s1 +2*s2)/6 */
    vxorpd   %ymm15, %ymm15, %ymm15
    vsubpd   %ymm0, %ymm15, %ymm15          /* -s0 (ymm0 still holds sum_a? Wait, we reused ymm0 for sum_a. But we need s0! We lost s0. 
                                               We must not overwrite s0..s4. We used ymm0 for s0 initially, but we overwrote it with sum_a. 
                                               This is a bug. We need to keep s0..s4 throughout. We should have saved them or used different registers. 
                                               Let's fix: we have ymm0-4 for s0-s4. We must not overwrite them. 
                                               In the right face, we used ymm0, ymm1, ymm2, ymm3, ymm4 for s0-s4. 
                                               We then used ymm0, ymm1, etc. as temporaries, but we must restore s0-s4 for left face. 
                                               We can reload them from memory, or keep them in registers that we don't overwrite. 
                                               Since we have many registers, we should have kept s0-s4 in ymm0-4 and used ymm11-15 for temporaries. 
                                               But we used ymm0-4 as temporaries. We need to reload s0-s4 before left face. 
                                               We'll reload them from memory (cheap). 
                                               Let's adjust: before left face, reload s0-s4. */
    /* We'll fix by reloading s0-s4 here. */
    vmovupd  (%r10), %ymm0
    vmovupd  56(%r10), %ymm1
    vmovupd  112(%r10), %ymm2
    vmovupd  168(%r10), %ymm3
    vmovupd  224(%r10), %ymm4

    vxorpd   %ymm15, %ymm15, %ymm15
    vsubpd   %ymm0, %ymm15, %ymm15          /* -s0 */
    vbroadcastsd five(%rip), %ymm0
    vmulpd   %ymm1, %ymm0, %ymm0            /* 5*s1 */
    vaddpd   %ymm0, %ymm15, %ymm15
    vbroadcastsd two(%rip), %ymm0
    vmulpd   %ymm2, %ymm0, %ymm0            /* 2*s2 */
    vaddpd   %ymm0, %ymm15, %ymm15
    vmulpd   %ymm8, %ymm15, %ymm15          /* term1 * c1_6 */
    vmulpd   %ymm11, %ymm15, %ymm15         /* w1*term1 */

    /* term2 = (2*s1 +5*s2 -s3)/6 */
    vbroadcastsd two(%rip), %ymm0
    vmulpd   %ymm1, %ymm0, %ymm0            /* 2*s1 */
    vbroadcastsd five(%rip), %ymm1
    vmulpd   %ymm2, %ymm1, %ymm1            /* 5*s2 */
    vaddpd   %ymm1, %ymm0, %ymm0
    vsubpd   %ymm3, %ymm0, %ymm0            /* -s3 */
    vmulpd   %ymm8, %ymm0, %ymm0            /* term2 * c1_6 */
    vmulpd   %ymm13, %ymm0, %ymm0           /* w2*term2 */
    vaddpd   %ymm0, %ymm15, %ymm15

    /* term3 = (11*s2 -7*s3 +2*s4)/6 */
    vbroadcastsd eleven(%rip), %ymm0
    vmulpd   %ymm2, %ymm0, %ymm0            /* 11*s2 */
    vbroadcastsd seven(%rip), %ymm1
    vmulpd   %ymm3, %ymm1, %ymm1            /* 7*s3 */
    vsubpd   %ymm1, %ymm0, %ymm0
    vbroadcastsd two(%rip), %ymm1
    vmulpd   %ymm4, %ymm1, %ymm1            /* 2*s4 */
    vaddpd   %ymm1, %ymm0, %ymm0
    vmulpd   %ymm8, %ymm0, %ymm0            /* term3 * c1_6 */
    vmulpd   %ymm14, %ymm0, %ymm0           /* w3*term3 */
    vaddpd   %ymm0, %ymm15, %ymm15          /* l in ymm15 */

    /* r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    vsubpd   %ymm5, one(%rip), %ymm11       /* 1-f in ymm11 (using memory operand for one) */
    vmulpd   %ymm5, %ymm10, %ymm12          /* f*r */
    vmulpd   %ymm11, %ymm2, %ymm13          /* (1-f)*s2 */
    vaddpd   %ymm13, %ymm12, %ymm10         /* new r in ymm10 */

    vmulpd   %ymm5, %ymm15, %ymm12          /* f*l */
    vmulpd   %ymm11, %ymm2, %ymm13          /* (1-f)*s2 */
    vaddpd   %ymm13, %ymm12, %ymm15         /* new l in ymm15 */

    /* Conditional: if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 */
    vsubpd   %ymm2, %ymm10, %ymm11          /* r-s2 */
    vsubpd   %ymm15, %ymm2, %ymm12          /* s2-l */
    vmulpd   %ymm12, %ymm11, %ymm11         /* (r-s2)*(s2-l) */
    vcmppd   $2, zero256(%rip), %ymm11, %ymm11  /* mask = (prod <= 0) */
    vmovapd  %ymm11, %ymm12                 /* save mask */

    /* r = mask ? s2 : r */
    vandpd   %ymm12, %ymm2, %ymm13
    vandnpd  %ymm12, %ymm10, %ymm10
    vorpd    %ymm13, %ymm10, %ymm10

    /* l = mask ? s2 : l */
    vandpd   %ymm12, %ymm2, %ymm13
    vandnpd  %ymm12, %ymm15, %ymm15
    vorpd    %ymm13, %ymm15, %ymm15

    /* Store results for v=0..3 */
    vmovupd  %ymm10, (%r13)         /* qp[7*i + 0..3] */
    vmovupd  %ymm15, (%r12)         /* qm[7*i + 0..3] */

    /* ---- Scalar part for variables v=4,5,6 ---- */
    /* We'll unroll for v=4,5,6. Use xmm registers. 
       xmm0 = smalldens, xmm1 = smallpres (preserved).
       xmm5 holds flat[i] (from earlier vmovsd). 
       We'll use xmm6-xmm15 for temporaries. */

    /* ---- v=4 (offset 32) ---- */
    movsd    32(%r10), %xmm7        /* s0 */
    movsd    88(%r10), %xmm8        /* s1 */
    movsd    144(%r10), %xmm9       /* s2 */
    movsd    200(%r10), %xmm10      /* s3 */
    movsd    256(%r10), %xmm11      /* s4 */
    movsd    %xmm5, %xmm12          /* f */

    /* b1 */
    movsd    %xmm8, %xmm13
    mulsd    two(%rip), %xmm13
    subsd    %xmm13, %xmm7
    addsd    %xmm9, %xmm13          /* t1 */
    movsd    %xmm8, %xmm14
    mulsd    four(%rip), %xmm14
    subsd    %xmm14, %xmm7
    movsd    %xmm9, %xmm15
    mulsd    three(%rip), %xmm15
    addsd    %xmm15, %xmm14         /* t2 */
    mulsd    %xmm13, %xmm13
    mulsd    %xmm14, %xmm14
    mulsd    c13_12(%rip), %xmm13
    mulsd    c1_4(%rip), %xmm14
    addsd    %xmm14, %xmm13         /* b1 in xmm13 */

    /* b2 */
    movsd    %xmm9, %xmm14
    mulsd    two(%rip), %xmm14
    subsd    %xmm14, %xmm8
    addsd    %xmm10, %xmm14         /* t1 */
    movsd    %xmm8, %xmm15
    subsd    %xmm10, %xmm15         /* t2 */
    mulsd    %xmm14, %xmm14
    mulsd    %xmm15, %xmm15
    mulsd    c13_12(%rip), %xmm14
    mulsd    c1_4(%rip), %xmm15
    addsd    %xmm15, %xmm14         /* b2 in xmm14 */

    /* b3 */
    movsd    %xmm10, %xmm15
    mulsd    two(%rip), %xmm15
    subsd    %xmm15, %xmm9
    addsd    %xmm11, %xmm15         /* t1 */
    movsd    %xmm9, %xmm2
    mulsd    three(%rip), %xmm2
    movsd    %xmm10, %xmm3
    mulsd    four(%rip), %xmm3
    subsd    %xmm3, %xmm2
    addsd    %xmm11, %xmm2          /* t2 */
    mulsd    %xmm15, %xmm15
    mulsd    %xmm2, %xmm2
    mulsd    c13_12(%rip), %xmm15
    mulsd    c1_4(%rip), %xmm2
    addsd    %xmm2, %xmm15          /* b3 in xmm15 */

    /* tau = |b1 - b3| */
    movsd    %xmm13, %xmm2
    subsd    %xmm15, %xmm2
    andpd    abs_mask128(%rip), %xmm2   /* tau in xmm2 */

    /* c1 = 1 + tau/(b1+eps) */
    movsd    %xmm13, %xmm3
    addsd    eps(%rip), %xmm3
    divsd    %xmm3, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm3             /* c1 in xmm3 */

    /* c2 = 1 + tau/(b2+eps) */
    movsd    %xmm14, %xmm4
    addsd    eps(%rip), %xmm4
    divsd    %xmm4, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm4             /* c2 in xmm4 */

    /* c3 = 1 + tau/(b3+eps) */
    movsd    %xmm15, %xmm5
    addsd    eps(%rip), %xmm5
    divsd    %xmm5, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm5             /* c3 in xmm5 */

    /* Right face */
    movsd    %xmm3, %xmm13
    mulsd    d1_right(%rip), %xmm13   /* a1 */
    movsd    %xmm4, %xmm14
    mulsd    d2_right(%rip), %xmm14   /* a2 */
    movsd    %xmm5, %xmm15
    mulsd    d3_right(%rip), %xmm15   /* a3 */
    movsd    %xmm13, %xmm6
    addsd    %xmm14, %xmm6
    addsd    %xmm15, %xmm6            /* sum_a */
    divsd    %xmm6, %xmm13            /* w1 */
    divsd    %xmm6, %xmm14            /* w2 */
    divsd    %xmm6, %xmm15            /* w3 */

    /* r = w1*term1 + w2*term2 + w3*term3 */
    /* term1 */
    movsd    %xmm7, %xmm6
    mulsd    two(%rip), %xmm6
    movsd    %xmm8, %xmm2
    mulsd    seven(%rip), %xmm2
    subsd    %xmm2, %xmm6
    movsd    %xmm9, %xmm2
    mulsd    eleven(%rip), %xmm2
    addsd    %xmm2, %xmm6
    mulsd    c1_6(%rip), %xmm6
    mulsd    %xmm13, %xmm6            /* w1*term1 */

    /* term2 */
    xorpd    %xmm2, %xmm2
    subsd    %xmm8, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm10, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm14, %xmm2
    addsd    %xmm2, %xmm6

    /* term3 */
    movsd    %xmm9, %xmm2
    mulsd    two(%rip), %xmm2
    movsd    %xmm10, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    subsd    %xmm11, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm15, %xmm2
    addsd    %xmm2, %xmm6             /* r in xmm6 */

    /* Left face */
    movsd    %xmm3, %xmm13
    mulsd    d1_left(%rip), %xmm13
    movsd    %xmm4, %xmm14
    mulsd    d2_left(%rip), %xmm14
    movsd    %xmm5, %xmm15
    mulsd    d3_left(%rip), %xmm15
    movsd    %xmm13, %xmm2
    addsd    %xmm14, %xmm2
    addsd    %xmm15, %xmm2            /* sum_a */
    divsd    %xmm2, %xmm13            /* w1 */
    divsd    %xmm2, %xmm14            /* w2 */
    divsd    %xmm2, %xmm15            /* w3 */

    /* l = w1*term1 + w2*term2 + w3*term3 */
    /* term1 */
    xorpd    %xmm2, %xmm2
    subsd    %xmm7, %xmm2
    movsd    %xmm8, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm13, %xmm2

    /* term2 */
    movsd    %xmm8, %xmm7
    mulsd    two(%rip), %xmm7
    movsd    %xmm9, %xmm8
    mulsd    five(%rip), %xmm8
    addsd    %xmm8, %xmm7
    subsd    %xmm10, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm14, %xmm7
    addsd    %xmm7, %xmm2

    /* term3 */
    movsd    %xmm9, %xmm7
    mulsd    eleven(%rip), %xmm7
    movsd    %xmm10, %xmm8
    mulsd    seven(%rip), %xmm8
    subsd    %xmm8, %xmm7
    movsd    %xmm11, %xmm8
    mulsd    two(%rip), %xmm8
    addsd    %xmm8, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm15, %xmm7
    addsd    %xmm7, %xmm2             /* l in xmm2 */

    /* r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    movsd    one(%rip), %xmm7
    subsd    %xmm12, %xmm7            /* 1-f */
    movsd    %xmm6, %xmm8
    mulsd    %xmm12, %xmm8            /* f*r */
    movsd    %xmm9, %xmm10
    mulsd    %xmm7, %xmm10            /* (1-f)*s2 */
    addsd    %xmm10, %xmm8            /* new r */
    movsd    %xmm2, %xmm10
    mulsd    %xmm12, %xmm10           /* f*l */
    movsd    %xmm9, %xmm11
    mulsd    %xmm7, %xmm11            /* (1-f)*s2 */
    addsd    %xmm11, %xmm10           /* new l */

    /* Conditional */
    movsd    %xmm8, %xmm11
    subsd    %xmm9, %xmm11            /* r-s2 */
    movsd    %xmm9, %xmm12
    subsd    %xmm10, %xmm12           /* s2-l */
    mulsd    %xmm12, %xmm11
    xorpd    %xmm13, %xmm13
    cmplesd  %xmm13, %xmm11, %xmm11   /* mask */
    movsd    %xmm9, %xmm13            /* s2 */
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm8
    orpd     %xmm13, %xmm8            /* r */
    movsd    %xmm9, %xmm13
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm10
    orpd     %xmm13, %xmm10           /* l */

    /* Store v=4 */
    movsd    %xmm10, 32(%r12)         /* qm[4] */
    movsd    %xmm8,  32(%r13)         /* qp[4] */

    /* ---- v=5 (offset 40) ---- */
    movsd    40(%r10), %xmm7
    movsd    96(%r10), %xmm8
    movsd    152(%r10), %xmm9
    movsd    208(%r10), %xmm10
    movsd    264(%r10), %xmm11
    movsd    %xmm5, %xmm12

    /* b1 */
    movsd    %xmm8, %xmm13
    mulsd    two(%rip), %xmm13
    subsd    %xmm13, %xmm7
    addsd    %xmm9, %xmm13
    movsd    %xmm8, %xmm14
    mulsd    four(%rip), %xmm14
    subsd    %xmm14, %xmm7
    movsd    %xmm9, %xmm15
    mulsd    three(%rip), %xmm15
    addsd    %xmm15, %xmm14
    mulsd    %xmm13, %xmm13
    mulsd    %xmm14, %xmm14
    mulsd    c13_12(%rip), %xmm13
    mulsd    c1_4(%rip), %xmm14
    addsd    %xmm14, %xmm13

    /* b2 */
    movsd    %xmm9, %xmm14
    mulsd    two(%rip), %xmm14
    subsd    %xmm14, %xmm8
    addsd    %xmm10, %xmm14
    movsd    %xmm8, %xmm15
    subsd    %xmm10, %xmm15
    mulsd    %xmm14, %xmm14
    mulsd    %xmm15, %xmm15
    mulsd    c13_12(%rip), %xmm14
    mulsd    c1_4(%rip), %xmm15
    addsd    %xmm15, %xmm14

    /* b3 */
    movsd    %xmm10, %xmm15
    mulsd    two(%rip), %xmm15
    subsd    %xmm15, %xmm9
    addsd    %xmm11, %xmm15
    movsd    %xmm9, %xmm2
    mulsd    three(%rip), %xmm2
    movsd    %xmm10, %xmm3
    mulsd    four(%rip), %xmm3
    subsd    %xmm3, %xmm2
    addsd    %xmm11, %xmm2
    mulsd    %xmm15, %xmm15
    mulsd    %xmm2, %xmm2
    mulsd    c13_12(%rip), %xmm15
    mulsd    c1_4(%rip), %xmm2
    addsd    %xmm2, %xmm15

    /* tau */
    movsd    %xmm13, %xmm2
    subsd    %xmm15, %xmm2
    andpd    abs_mask128(%rip), %xmm2

    /* c1 */
    movsd    %xmm13, %xmm3
    addsd    eps(%rip), %xmm3
    divsd    %xmm3, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm3
    /* c2 */
    movsd    %xmm14, %xmm4
    addsd    eps(%rip), %xmm4
    divsd    %xmm4, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm4
    /* c3 */
    movsd    %xmm15, %xmm5
    addsd    eps(%rip), %xmm5
    divsd    %xmm5, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm5

    /* Right face */
    movsd    %xmm3, %xmm13
    mulsd    d1_right(%rip), %xmm13
    movsd    %xmm4, %xmm14
    mulsd    d2_right(%rip), %xmm14
    movsd    %xmm5, %xmm15
    mulsd    d3_right(%rip), %xmm15
    movsd    %xmm13, %xmm6
    addsd    %xmm14, %xmm6
    addsd    %xmm15, %xmm6
    divsd    %xmm6, %xmm13
    divsd    %xmm6, %xmm14
    divsd    %xmm6, %xmm15

    /* r */
    movsd    %xmm7, %xmm6
    mulsd    two(%rip), %xmm6
    movsd    %xmm8, %xmm2
    mulsd    seven(%rip), %xmm2
    subsd    %xmm2, %xmm6
    movsd    %xmm9, %xmm2
    mulsd    eleven(%rip), %xmm2
    addsd    %xmm2, %xmm6
    mulsd    c1_6(%rip), %xmm6
    mulsd    %xmm13, %xmm6
    xorpd    %xmm2, %xmm2
    subsd    %xmm8, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm10, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm14, %xmm2
    addsd    %xmm2, %xmm6
    movsd    %xmm9, %xmm2
    mulsd    two(%rip), %xmm2
    movsd    %xmm10, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    subsd    %xmm11, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm15, %xmm2
    addsd    %xmm2, %xmm6

    /* Left face */
    movsd    %xmm3, %xmm13
    mulsd    d1_left(%rip), %xmm13
    movsd    %xmm4, %xmm14
    mulsd    d2_left(%rip), %xmm14
    movsd    %xmm5, %xmm15
    mulsd    d3_left(%rip), %xmm15
    movsd    %xmm13, %xmm2
    addsd    %xmm14, %xmm2
    addsd    %xmm15, %xmm2
    divsd    %xmm2, %xmm13
    divsd    %xmm2, %xmm14
    divsd    %xmm2, %xmm15
    xorpd    %xmm2, %xmm2
    subsd    %xmm7, %xmm2
    movsd    %xmm8, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm13, %xmm2
    movsd    %xmm8, %xmm7
    mulsd    two(%rip), %xmm7
    movsd    %xmm9, %xmm8
    mulsd    five(%rip), %xmm8
    addsd    %xmm8, %xmm7
    subsd    %xmm10, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm14, %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    eleven(%rip), %xmm7
    movsd    %xmm10, %xmm8
    mulsd    seven(%rip), %xmm8
    subsd    %xmm8, %xmm7
    movsd    %xmm11, %xmm8
    mulsd    two(%rip), %xmm8
    addsd    %xmm8, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm15, %xmm7
    addsd    %xmm7, %xmm2

    /* r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    movsd    one(%rip), %xmm7
    subsd    %xmm12, %xmm7
    movsd    %xmm6, %xmm8
    mulsd    %xmm12, %xmm8
    movsd    %xmm9, %xmm10
    mulsd    %xmm7, %xmm10
    addsd    %xmm10, %xmm8
    movsd    %xmm2, %xmm10
    mulsd    %xmm12, %xmm10
    movsd    %xmm9, %xmm11
    mulsd    %xmm7, %xmm11
    addsd    %xmm11, %xmm10

    /* Conditional */
    movsd    %xmm8, %xmm11
    subsd    %xmm9, %xmm11
    movsd    %xmm9, %xmm12
    subsd    %xmm10, %xmm12
    mulsd    %xmm12, %xmm11
    xorpd    %xmm13, %xmm13
    cmplesd  %xmm13, %xmm11, %xmm11
    movsd    %xmm9, %xmm13
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm8
    orpd     %xmm13, %xmm8
    movsd    %xmm9, %xmm13
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm10
    orpd     %xmm13, %xmm10

    movsd    %xmm10, 40(%r12)
    movsd    %xmm8,  40(%r13)

    /* ---- v=6 (offset 48) ---- */
    movsd    48(%r10), %xmm7
    movsd    104(%r10), %xmm8
    movsd    160(%r10), %xmm9
    movsd    216(%r10), %xmm10
    movsd    272(%r10), %xmm11
    movsd    %xmm5, %xmm12

    /* b1 */
    movsd    %xmm8, %xmm13
    mulsd    two(%rip), %xmm13
    subsd    %xmm13, %xmm7
    addsd    %xmm9, %xmm13
    movsd    %xmm8, %xmm14
    mulsd    four(%rip), %xmm14
    subsd    %xmm14, %xmm7
    movsd    %xmm9, %xmm15
    mulsd    three(%rip), %xmm15
    addsd    %xmm15, %xmm14
    mulsd    %xmm13, %xmm13
    mulsd    %xmm14, %xmm14
    mulsd    c13_12(%rip), %xmm13
    mulsd    c1_4(%rip), %xmm14
    addsd    %xmm14, %xmm13

    /* b2 */
    movsd    %xmm9, %xmm14
    mulsd    two(%rip), %xmm14
    subsd    %xmm14, %xmm8
    addsd    %xmm10, %xmm14
    movsd    %xmm8, %xmm15
    subsd    %xmm10, %xmm15
    mulsd    %xmm14, %xmm14
    mulsd    %xmm15, %xmm15
    mulsd    c13_12(%rip), %xmm14
    mulsd    c1_4(%rip), %xmm15
    addsd    %xmm15, %xmm14

    /* b3 */
    movsd    %xmm10, %xmm15
    mulsd    two(%rip), %xmm15
    subsd    %xmm15, %xmm9
    addsd    %xmm11, %xmm15
    movsd    %xmm9, %xmm2
    mulsd    three(%rip), %xmm2
    movsd    %xmm10, %xmm3
    mulsd    four(%rip), %xmm3
    subsd    %xmm3, %xmm2
    addsd    %xmm11, %xmm2
    mulsd    %xmm15, %xmm15
    mulsd    %xmm2, %xmm2
    mulsd    c13_12(%rip), %xmm15
    mulsd    c1_4(%rip), %xmm2
    addsd    %xmm2, %xmm15

    /* tau */
    movsd    %xmm13, %xmm2
    subsd    %xmm15, %xmm2
    andpd    abs_mask128(%rip), %xmm2

    /* c1 */
    movsd    %xmm13, %xmm3
    addsd    eps(%rip), %xmm3
    divsd    %xmm3, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm3
    /* c2 */
    movsd    %xmm14, %xmm4
    addsd    eps(%rip), %xmm4
    divsd    %xmm4, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm4
    /* c3 */
    movsd    %xmm15, %xmm5
    addsd    eps(%rip), %xmm5
    divsd    %xmm5, %xmm2
    addsd    one(%rip), %xmm2
    movsd    %xmm2, %xmm5

    /* Right face */
    movsd    %xmm3, %xmm13
    mulsd    d1_right(%rip), %xmm13
    movsd    %xmm4, %xmm14
    mulsd    d2_right(%rip), %xmm14
    movsd    %xmm5, %xmm15
    mulsd    d3_right(%rip), %xmm15
    movsd    %xmm13, %xmm6
    addsd    %xmm14, %xmm6
    addsd    %xmm15, %xmm6
    divsd    %xmm6, %xmm13
    divsd    %xmm6, %xmm14
    divsd    %xmm6, %xmm15

    /* r */
    movsd    %xmm7, %xmm6
    mulsd    two(%rip), %xmm6
    movsd    %xmm8, %xmm2
    mulsd    seven(%rip), %xmm2
    subsd    %xmm2, %xmm6
    movsd    %xmm9, %xmm2
    mulsd    eleven(%rip), %xmm2
    addsd    %xmm2, %xmm6
    mulsd    c1_6(%rip), %xmm6
    mulsd    %xmm13, %xmm6
    xorpd    %xmm2, %xmm2
    subsd    %xmm8, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm10, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm14, %xmm2
    addsd    %xmm2, %xmm6
    movsd    %xmm9, %xmm2
    mulsd    two(%rip), %xmm2
    movsd    %xmm10, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    subsd    %xmm11, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm15, %xmm2
    addsd    %xmm2, %xmm6

    /* Left face */
    movsd    %xmm3, %xmm13
    mulsd    d1_left(%rip), %xmm13
    movsd    %xmm4, %xmm14
    mulsd    d2_left(%rip), %xmm14
    movsd    %xmm5, %xmm15
    mulsd    d3_left(%rip), %xmm15
    movsd    %xmm13, %xmm2
    addsd    %xmm14, %xmm2
    addsd    %xmm15, %xmm2
    divsd    %xmm2, %xmm13
    divsd    %xmm2, %xmm14
    divsd    %xmm2, %xmm15
    xorpd    %xmm2, %xmm2
    subsd    %xmm7, %xmm2
    movsd    %xmm8, %xmm7
    mulsd    five(%rip), %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    two(%rip), %xmm7
    addsd    %xmm7, %xmm2
    mulsd    c1_6(%rip), %xmm2
    mulsd    %xmm13, %xmm2
    movsd    %xmm8, %xmm7
    mulsd    two(%rip), %xmm7
    movsd    %xmm9, %xmm8
    mulsd    five(%rip), %xmm8
    addsd    %xmm8, %xmm7
    subsd    %xmm10, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm14, %xmm7
    addsd    %xmm7, %xmm2
    movsd    %xmm9, %xmm7
    mulsd    eleven(%rip), %xmm7
    movsd    %xmm10, %xmm8
    mulsd    seven(%rip), %xmm8
    subsd    %xmm8, %xmm7
    movsd    %xmm11, %xmm8
    mulsd    two(%rip), %xmm8
    addsd    %xmm8, %xmm7
    mulsd    c1_6(%rip), %xmm7
    mulsd    %xmm15, %xmm7
    addsd    %xmm7, %xmm2

    /* r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    movsd    one(%rip), %xmm7
    subsd    %xmm12, %xmm7
    movsd    %xmm6, %xmm8
    mulsd    %xmm12, %xmm8
    movsd    %xmm9, %xmm10
    mulsd    %xmm7, %xmm10
    addsd    %xmm10, %xmm8
    movsd    %xmm2, %xmm10
    mulsd    %xmm12, %xmm10
    movsd    %xmm9, %xmm11
    mulsd    %xmm7, %xmm11
    addsd    %xmm11, %xmm10

    /* Conditional */
    movsd    %xmm8, %xmm11
    subsd    %xmm9, %xmm11
    movsd    %xmm9, %xmm12
    subsd    %xmm10, %xmm12
    mulsd    %xmm12, %xmm11
    xorpd    %xmm13, %xmm13
    cmplesd  %xmm13, %xmm11, %xmm11
    movsd    %xmm9, %xmm13
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm8
    orpd     %xmm13, %xmm8
    movsd    %xmm9, %xmm13
    andpd    %xmm11, %xmm13
    andnpd   %xmm11, %xmm10
    orpd     %xmm13, %xmm10

    movsd    %xmm10, 48(%r12)
    movsd    %xmm8,  48(%r13)

    /* ---- Clamp density (v=0) and pressure (v=4) ---- */
    /* density */
    movsd    (%r12), %xmm2
    maxsd    %xmm0, %xmm2
    movsd    %xmm2, (%r12)
    movsd    (%r13), %xmm2
    maxsd    %xmm0, %xmm2
    movsd    %xmm2, (%r13)
    /* pressure */
    movsd    32(%r12), %xmm2
    maxsd    %xmm1, %xmm2
    movsd    %xmm2, 32(%r12)
    movsd    32(%r13), %xmm2
    maxsd    %xmm1, %xmm2
    movsd    %xmm2, 32(%r13)

    /* Advance pointers to next cell */
    addq     $56, %r10      /* q_ptr += 7*8 */
    addq     $8,  %r11      /* flat_ptr += 8 */
    addq     $56, %r12      /* qm_ptr += 56 */
    addq     $56, %r13      /* qp_ptr += 56 */
    decq     %rcx
    jnz      .loop_cell

.end_loop:
    /* Restore vector registers */
    vmovapd  0(%rsp), %ymm6
    vmovapd  32(%rsp), %ymm7
    vmovapd  64(%rsp), %ymm8
    vmovapd  96(%rsp), %ymm9
    vmovapd  128(%rsp), %ymm10
    vmovapd  160(%rsp), %ymm11
    vmovapd  192(%rsp), %ymm12
    vmovapd  224(%rsp), %ymm13
    vmovapd  256(%rsp), %ymm14
    vmovapd  288(%rsp), %ymm15
    addq     $320, %rsp

    /* Restore general registers */
    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbp
    popq     %rbx
    ret

.size spark_weno, .-spark_weno
