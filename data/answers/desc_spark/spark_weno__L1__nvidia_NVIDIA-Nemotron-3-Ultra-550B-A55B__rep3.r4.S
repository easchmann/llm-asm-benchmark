/* spark_weno.S - WENO reconstruction for 7 variables per cell */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention */

.section .rodata
.align 16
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
d1r:        .double 0.1                  /* d1_right */
d2r:        .double 0.6                  /* d2_right */
d3r:        .double 0.3                  /* d3_right */
d1l:        .double 0.3                  /* d1_left */
d2l:        .double 0.6                  /* d2_left */
d3l:        .double 0.1                  /* d3_left */
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0  /* absolute value mask for xmm */
zero:       .quad 0, 0                   /* zero for xmm */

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

    /* Save callee-saved vector registers (xmm6-xmm15) */
    subq    $160, %rsp
    vmovupd %xmm6,  0(%rsp)
    vmovupd %xmm7, 16(%rsp)
    vmovupd %xmm8, 32(%rsp)
    vmovupd %xmm9, 48(%rsp)
    vmovupd %xmm10, 64(%rsp)
    vmovupd %xmm11, 80(%rsp)
    vmovupd %xmm12, 96(%rsp)
    vmovupd %xmm13, 112(%rsp)
    vmovupd %xmm14, 128(%rsp)
    vmovupd %xmm15, 144(%rsp)

    /* Spill area for temporaries (128 bytes) */
    subq    $128, %rsp

    /* Load constants into xmm6-xmm14 (xmm15 kept free for temps) */
    vmovsd  c13_12(%rip), %xmm6
    vmovsd  c1_4(%rip),   %xmm7
    vmovsd  c1_6(%rip),   %xmm8
    vmovsd  eps(%rip),    %xmm9
    vmovsd  one(%rip),    %xmm10
    vmovsd  two(%rip),    %xmm11
    vmovsd  three(%rip),  %xmm12
    vmovsd  four(%rip),   %xmm13
    vmovsd  five(%rip),   %xmm14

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
    movq    %rsi, %r10          /* q_cur = q (points to cell -2 for i=0) */
    movq    %rdx, %r11          /* flat_ptr = flat */
    movq    %r8,  %r12          /* qm_ptr = qm (current cell) */
    movq    %r9,  %r13          /* qp_ptr = qp (current cell) */
    movq    %rdi, %rcx          /* rcx = n (loop counter) */

    /* Save smalldens and smallpres in spill area */
    vmovsd  %xmm0, 112(%rsp)    /* smalldens */
    vmovsd  %xmm1, 120(%rsp)    /* smallpres */

    /* Main loop over cells i = 0 .. n-1 */
.loop_cell:
    testq   %rcx, %rcx
    jz      .end_loop

    /* Load flat[i] -> xmm5 */
    vmovsd  (%r11), %xmm5

    /* Loop over variables v = 0 .. 6 (rbx = v*8) */
    xorl    %ebx, %ebx
.loop_var:
    /* Load s0..s4 for variable v */
    vmovsd  (%r10, %rbx, 8), %xmm0        /* s0 */
    vmovsd  56(%r10, %rbx, 8), %xmm1      /* s1 */
    vmovsd  112(%r10, %rbx, 8), %xmm2     /* s2 */
    vmovsd  168(%r10, %rbx, 8), %xmm3     /* s3 */
    vmovsd  224(%r10, %rbx, 8), %xmm4     /* s4 */

    /* ---- Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
    /* t1 = s0 - 2*s1 + s2 (xmm14) */
    vmulsd  %xmm11, %xmm1, %xmm14         /* 2*s1 */
    vsubsd  %xmm14, %xmm0, %xmm14         /* s0 - 2*s1 */
    vaddsd  %xmm2, %xmm14, %xmm14         /* t1 */

    /* t2 = s0 - 4*s1 + 3*s2 (xmm15) */
    vmulsd  %xmm13, %xmm1, %xmm15         /* 4*s1 */
    vsubsd  %xmm15, %xmm0, %xmm15         /* s0 - 4*s1 */
    vmovsd  %xmm15, 8(%rsp)               /* spill s0-4*s1 */
    vmulsd  %xmm12, %xmm2, %xmm15         /* 3*s2 */
    vaddsd  8(%rsp), %xmm15, %xmm15       /* t2 */

    /* b1 */
    vmulsd  %xmm14, %xmm14, %xmm14        /* t1^2 */
    vmulsd  %xmm6, %xmm14, %xmm14         /* c13/12 * t1^2 */
    vmulsd  %xmm15, %xmm15, %xmm15        /* t2^2 */
    vmulsd  %xmm7, %xmm15, %xmm15         /* c1/4 * t2^2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* b1 */
    vmovsd  %xmm14, 0(%rsp)               /* store b1 (B1) */

    /* ---- Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    /* t1 = s1 - 2*s2 + s3 (xmm14) */
    vmulsd  %xmm11, %xmm2, %xmm14         /* 2*s2 */
    vsubsd  %xmm14, %xmm1, %xmm14         /* s1 - 2*s2 */
    vaddsd  %xmm3, %xmm14, %xmm14         /* t1 */

    /* t2 = s1 - s3 (xmm15) */
    vsubsd  %xmm3, %xmm1, %xmm15          /* t2 */

    /* b2 */
    vmulsd  %xmm14, %xmm14, %xmm14        /* t1^2 */
    vmulsd  %xmm6, %xmm14, %xmm14         /* c13/12 * t1^2 */
    vmulsd  %xmm15, %xmm15, %xmm15        /* t2^2 */
    vmulsd  %xmm7, %xmm15, %xmm15         /* c1/4 * t2^2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* b2 */
    vmovsd  %xmm14, 8(%rsp)               /* store b2 (B2) */

    /* ---- Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---- */
    /* t1 = s2 - 2*s3 + s4 (xmm14) */
    vmulsd  %xmm11, %xmm3, %xmm14         /* 2*s3 */
    vsubsd  %xmm14, %xmm2, %xmm14         /* s2 - 2*s3 */
    vaddsd  %xmm4, %xmm14, %xmm14         /* t1 */

    /* t2 = 3*s2 - 4*s3 + s4 (xmm15) */
    vmulsd  %xmm12, %xmm2, %xmm15         /* 3*s2 */
    vmovsd  %xmm15, 16(%rsp)              /* spill 3*s2 */
    vmulsd  %xmm13, %xmm3, %xmm15         /* 4*s3 */
    vsubsd  %xmm15, 16(%rsp), %xmm15      /* 3*s2 - 4*s3 */
    vaddsd  %xmm4, %xmm15, %xmm15         /* t2 */

    /* b3 */
    vmulsd  %xmm14, %xmm14, %xmm14        /* t1^2 */
    vmulsd  %xmm6, %xmm14, %xmm14         /* c13/12 * t1^2 */
    vmulsd  %xmm15, %xmm15, %xmm15        /* t2^2 */
    vmulsd  %xmm7, %xmm15, %xmm15         /* c1/4 * t2^2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* b3 */
    vmovsd  %xmm14, 16(%rsp)              /* store b3 (B3) */

    /* ---- tau = |b1 - b3| ---- */
    vmovsd  0(%rsp), %xmm14               /* b1 */
    vsubsd  16(%rsp), %xmm14, %xmm14      /* b1 - b3 */
    vandpd  abs_mask(%rip), %xmm14, %xmm14 /* tau */
    vmovsd  %xmm14, 24(%rsp)              /* store tau (TAU) */

    /* ---- c1 = 1 + tau/(b1+eps) ---- */
    vmovsd  0(%rsp), %xmm15               /* b1 */
    vaddsd  %xmm9, %xmm15, %xmm15         /* b1+eps */
    vmovsd  24(%rsp), %xmm14              /* tau */
    vdivsd  %xmm15, %xmm14, %xmm14        /* tau/(b1+eps) */
    vaddsd  %xmm10, %xmm14, %xmm14        /* c1 */
    vmovsd  %xmm14, 32(%rsp)              /* store c1 (C1) */

    /* ---- c2 = 1 + tau/(b2+eps) ---- */
    vmovsd  8(%rsp), %xmm15               /* b2 */
    vaddsd  %xmm9, %xmm15, %xmm15         /* b2+eps */
    vmovsd  24(%rsp), %xmm14              /* tau */
    vdivsd  %xmm15, %xmm14, %xmm14        /* tau/(b2+eps) */
    vaddsd  %xmm10, %xmm14, %xmm14        /* c2 */
    vmovsd  %xmm14, 40(%rsp)              /* store c2 (C2) */

    /* ---- c3 = 1 + tau/(b3+eps) ---- */
    vmovsd  16(%rsp), %xmm15              /* b3 */
    vaddsd  %xmm9, %xmm15, %xmm15         /* b3+eps */
    vmovsd  24(%rsp), %xmm14              /* tau */
    vdivsd  %xmm15, %xmm14, %xmm14        /* tau/(b3+eps) */
    vaddsd  %xmm10, %xmm14, %xmm14        /* c3 */
    vmovsd  %xmm14, 48(%rsp)              /* store c3 (C3) */

    /* ---- Right face reconstruction ---- */
    /* sum_a = d1r*c1 + d2r*c2 + d3r*c3 */
    vmovsd  d1r(%rip), %xmm15
    vmovsd  32(%rsp), %xmm14              /* c1 */
    vmulsd  %xmm14, %xmm15, %xmm15        /* a1 */
    vmovsd  d2r(%rip), %xmm14
    vmovsd  40(%rsp), %xmm0               /* c2 (clobbers s0) */
    vmulsd  %xmm0, %xmm14, %xmm14         /* a2 */
    vaddsd  %xmm14, %xmm15, %xmm15        /* a1+a2 */
    vmovsd  d3r(%rip), %xmm14
    vmovsd  48(%rsp), %xmm0               /* c3 */
    vmulsd  %xmm0, %xmm14, %xmm14         /* a3 */
    vaddsd  %xmm14, %xmm15, %xmm15        /* sum_a */
    vmovsd  %xmm15, 56(%rsp)              /* store sum_a (SUM_A) */

    /* Reload s0 (clobbered above) */
    vmovsd  (%r10, %rbx, 8), %xmm0        /* s0 */

    /* r = w1*term1 + w2*term2 + w3*term3 */
    /* term1 = (2*s0 -7*s1 +11*s2)/6 */
    vmovsd  %xmm11, %xmm14                /* two */
    vmulsd  %xmm14, %xmm0, %xmm14         /* 2*s0 */
    vmovsd  seven(%rip), %xmm15
    vmulsd  %xmm15, %xmm1, %xmm15         /* 7*s1 */
    vsubsd  %xmm15, %xmm14, %xmm14        /* 2*s0 - 7*s1 */
    vmovsd  eleven(%rip), %xmm15
    vmulsd  %xmm15, %xmm2, %xmm15         /* 11*s2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* 2*s0 -7*s1 +11*s2 */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term1 */

    /* w1 = a1/sum_a = d1r*c1/sum_a */
    vmovsd  d1r(%rip), %xmm15
    vmovsd  32(%rsp), %xmm0               /* c1 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a1 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w1 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w1*term1 */
    vmovsd  %xmm14, 64(%rsp)              /* r (R_VAL) */

    /* term2 = (-s1 +5*s2 +2*s3)/6 */
    vmovsd  %xmm11, %xmm14                /* two */
    vmulsd  %xmm14, %xmm3, %xmm14         /* 2*s3 */
    vmovsd  five(%rip), %xmm15
    vmulsd  %xmm15, %xmm2, %xmm15         /* 5*s2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* 2*s3 + 5*s2 */
    vsubsd  %xmm1, %xmm14, %xmm14         /* -s1 + ... */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term2 */

    /* w2 = a2/sum_a = d2r*c2/sum_a */
    vmovsd  d2r(%rip), %xmm15
    vmovsd  40(%rsp), %xmm0               /* c2 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a2 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w2 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w2*term2 */
    vaddsd  %xmm14, 64(%rsp), %xmm14      /* r += */
    vmovsd  %xmm14, 64(%rsp)

    /* term3 = (2*s2 +5*s3 -s4)/6 */
    vmovsd  %xmm11, %xmm14                /* two */
    vmulsd  %xmm14, %xmm2, %xmm14         /* 2*s2 */
    vmovsd  five(%rip), %xmm15
    vmulsd  %xmm15, %xmm3, %xmm15         /* 5*s3 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* 2*s2 + 5*s3 */
    vsubsd  %xmm4, %xmm14, %xmm14         /* -s4 */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term3 */

    /* w3 = a3/sum_a = d3r*c3/sum_a */
    vmovsd  d3r(%rip), %xmm15
    vmovsd  48(%rsp), %xmm0               /* c3 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a3 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w3 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w3*term3 */
    vaddsd  %xmm14, 64(%rsp), %xmm14      /* r += */
    vmovsd  %xmm14, 64(%rsp)              /* final r */

    /* ---- Left face reconstruction ---- */
    /* sum_a = d1l*c1 + d2l*c2 + d3l*c3 */
    vmovsd  d1l(%rip), %xmm15
    vmovsd  32(%rsp), %xmm14              /* c1 */
    vmulsd  %xmm14, %xmm15, %xmm15        /* a1 */
    vmovsd  d2l(%rip), %xmm14
    vmovsd  40(%rsp), %xmm0               /* c2 */
    vmulsd  %xmm0, %xmm14, %xmm14         /* a2 */
    vaddsd  %xmm14, %xmm15, %xmm15        /* a1+a2 */
    vmovsd  d3l(%rip), %xmm14
    vmovsd  48(%rsp), %xmm0               /* c3 */
    vmulsd  %xmm0, %xmm14, %xmm14         /* a3 */
    vaddsd  %xmm14, %xmm15, %xmm15        /* sum_a */
    vmovsd  %xmm15, 56(%rsp)              /* store sum_a */

    /* Reload s0 for left face term1 */
    vmovsd  (%r10, %rbx, 8), %xmm0        /* s0 */

    /* term1 = (-s0 +5*s1 +2*s2)/6 */
    vmovsd  %xmm11, %xmm14                /* two */
    vmulsd  %xmm14, %xmm2, %xmm14         /* 2*s2 */
    vmovsd  five(%rip), %xmm15
    vmulsd  %xmm15, %xmm1, %xmm15         /* 5*s1 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* 2*s2 + 5*s1 */
    vsubsd  %xmm0, %xmm14, %xmm14         /* -s0 */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term1 */

    /* w1 = a1/sum_a */
    vmovsd  d1l(%rip), %xmm15
    vmovsd  32(%rsp), %xmm0               /* c1 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a1 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w1 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w1*term1 */
    vmovsd  %xmm14, 72(%rsp)              /* l (L_VAL) */

    /* term2 = (2*s1 +5*s2 -s3)/6 */
    vmovsd  %xmm11, %xmm14                /* two */
    vmulsd  %xmm14, %xmm1, %xmm14         /* 2*s1 */
    vmovsd  five(%rip), %xmm15
    vmulsd  %xmm15, %xmm2, %xmm15         /* 5*s2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* 2*s1 + 5*s2 */
    vsubsd  %xmm3, %xmm14, %xmm14         /* -s3 */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term2 */

    /* w2 = a2/sum_a */
    vmovsd  d2l(%rip), %xmm15
    vmovsd  40(%rsp), %xmm0               /* c2 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a2 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w2 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w2*term2 */
    vaddsd  %xmm14, 72(%rsp), %xmm14      /* l += */
    vmovsd  %xmm14, 72(%rsp)

    /* term3 = (11*s2 -7*s3 +2*s4)/6 */
    vmovsd  eleven(%rip), %xmm14
    vmulsd  %xmm14, %xmm2, %xmm14         /* 11*s2 */
    vmovsd  seven(%rip), %xmm15
    vmulsd  %xmm15, %xmm3, %xmm15         /* 7*s3 */
    vsubsd  %xmm15, %xmm14, %xmm14        /* 11*s2 - 7*s3 */
    vmovsd  %xmm11, %xmm15                /* two */
    vmulsd  %xmm15, %xmm4, %xmm15         /* 2*s4 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* +2*s4 */
    vmulsd  %xmm8, %xmm14, %xmm14         /* term3 */

    /* w3 = a3/sum_a */
    vmovsd  d3l(%rip), %xmm15
    vmovsd  48(%rsp), %xmm0               /* c3 */
    vmulsd  %xmm0, %xmm15, %xmm15         /* a3 */
    vmovsd  56(%rsp), %xmm0               /* sum_a */
    vdivsd  %xmm0, %xmm15, %xmm15         /* w3 */
    vmulsd  %xmm15, %xmm14, %xmm14        /* w3*term3 */
    vaddsd  %xmm14, 72(%rsp), %xmm14      /* l += */
    vmovsd  %xmm14, 72(%rsp)              /* final l */

    /* ---- Blending: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2 ---- */
    vmovsd  64(%rsp), %xmm14              /* r */
    vmovsd  %xmm10, %xmm15                /* one */
    vsubsd  %xmm5, %xmm15, %xmm15         /* 1-f */
    vmulsd  %xmm5, %xmm14, %xmm14         /* f*r */
    vmulsd  %xmm15, %xmm2, %xmm15         /* (1-f)*s2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* blended r */
    vmovsd  %xmm14, 64(%rsp)

    vmovsd  72(%rsp), %xmm14              /* l */
    vmovsd  %xmm10, %xmm15                /* one */
    vsubsd  %xmm5, %xmm15, %xmm15         /* 1-f */
    vmulsd  %xmm5, %xmm14, %xmm14         /* f*l */
    vmulsd  %xmm15, %xmm2, %xmm15         /* (1-f)*s2 */
    vaddsd  %xmm15, %xmm14, %xmm14        /* blended l */
    vmovsd  %xmm14, 72(%rsp)

    /* ---- Limiting: if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 ---- */
    vmovsd  64(%rsp), %xmm14              /* r */
    vsubsd  %xmm2, %xmm14, %xmm14         /* r-s2 */
    vmovsd  72(%rsp), %xmm15              /* l */
    vsubsd  %xmm15, %xmm2, %xmm15         /* s2-l */
    vmulsd  %xmm15, %xmm14, %xmm14        /* (r-s2)*(s2-l) */
    vmovsd  zero(%rip), %xmm15            /* 0 */
    vucomisd %xmm15, %xmm14               /* compare with 0 */
    jbe     .limit_var                    /* if <=0 jump */
    jmp     .store_var
.limit_var:
    vmovsd  %xmm2, %xmm14                 /* r = s2 */
    vmovsd  %xmm14, 64(%rsp)
    vmovsd  %xmm2, %xmm14                 /* l = s2 */
    vmovsd  %xmm14, 72(%rsp)
.store_var:

    /* Store results to qp and qm */
    vmovsd  64(%rsp), %xmm14              /* r */
    vmovsd  %xmm14, (%r13, %rbx, 8)       /* qp[7*i+v] */
    vmovsd  72(%rsp), %xmm14              /* l */
    vmovsd  %xmm14, (%r12, %rbx, 8)       /* qm[7*i+v] */

    /* Next variable */
    addq    $8, %rbx
    cmpq    $56, %rbx
    jne     .loop_var

    /* ---- Clamp density (v=0) and pressure (v=4) for this cell ---- */
    /* qm density */
    vmovsd  (%r12), %xmm14
    vmovsd  112(%rsp), %xmm15             /* smalldens */
    vmaxsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, (%r12)

    /* qp density */
    vmovsd  (%r13), %xmm14
    vmaxsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, (%r13)

    /* qm pressure (offset 32 = 4*8) */
    vmovsd  32(%r12), %xmm14
    vmovsd  120(%rsp), %xmm15             /* smallpres */
    vmaxsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, 32(%r12)

    /* qp pressure */
    vmovsd  32(%r13), %xmm14
    vmaxsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, 32(%r13)

    /* Advance pointers for next cell */
    addq    $56, %r10                     /* q_cur += 56 */
    addq    $8,  %r11                     /* flat_ptr += 8 */
    addq    $56, %r12                     /* qm_ptr += 56 */
    addq    $56, %r13                     /* qp_ptr += 56 */
    decq    %rcx
    jnz     .loop_cell

.end_loop:
    /* Restore vector registers */
    addq    $128, %rsp                    /* spill area */
    vmovupd 0(%rsp), %xmm6
    vmovupd 16(%rsp), %xmm7
    vmovupd 32(%rsp), %xmm8
    vmovupd 48(%rsp), %xmm9
    vmovupd 64(%rsp), %xmm10
    vmovupd 80(%rsp), %xmm11
    vmovupd 96(%rsp), %xmm12
    vmovupd 112(%rsp), %xmm13
    vmovupd 128(%rsp), %xmm14
    vmovupd 144(%rsp), %xmm15
    addq    $160, %rsp

    /* Restore general registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret
