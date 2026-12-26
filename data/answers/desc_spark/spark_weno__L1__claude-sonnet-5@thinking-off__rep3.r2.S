/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV x86-64 calling convention:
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
    .type spark_weno,@function

spark_weno:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* stack layout:
       0(%rsp)  = smalldens
       8(%rsp)  = smallpres
       16(%rsp) = b1
       24(%rsp) = b2
       32(%rsp) = b3
       40(%rsp) = tau
       48(%rsp) = r (weno, before blend)
       56(%rsp) = f
    */
    sub     $64, %rsp

    movq    %rdi, %r15          /* n */
    movq    %rsi, %r12          /* q */
    movq    %rdx, %r13          /* flat */
    movq    %rcx, %r14          /* qm */
    movq    %r8,  %rbx          /* qp */

    movsd   %xmm0, 0(%rsp)      /* smalldens */
    movsd   %xmm1, 8(%rsp)      /* smallpres */

    testq   %r15, %r15
    jle     .Ldone

    xorq    %r9, %r9            /* i = 0 */

.Lloop_i:
    movsd   (%r13, %r9, 8), %xmm8
    movsd   %xmm8, 56(%rsp)     /* save f */

    /* pointer to cell (i-2) in q == q + 7*i*8 bytes
       because cell index i corresponds to q offset 7*(i+2),
       and cell i-2 corresponds to q offset 7*i */
    movq    %r9, %r10
    imulq   $56, %r10, %r10
    addq    %r12, %r10

    xorq    %r11, %r11          /* v = 0 */

.Lloop_v:
    movsd   0(%r10, %r11, 8), %xmm0      /* s0 */
    movsd   56(%r10, %r11, 8), %xmm1     /* s1 */
    movsd   112(%r10, %r11, 8), %xmm2    /* s2 */
    movsd   168(%r10, %r11, 8), %xmm3    /* s3 */
    movsd   224(%r10, %r11, 8), %xmm4    /* s4 */

    /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5          /* t1 */

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lthree(%rip), %xmm7
    addsd   %xmm7, %xmm6          /* t2 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b1 */
    movsd   %xmm5, 16(%rsp)

    /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5          /* t1 */

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6          /* t2 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b2 */
    movsd   %xmm5, 24(%rsp)

    /* ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---- */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5          /* t1 */

    movsd   %xmm2, %xmm6
    mulsd   .Lthree(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6          /* t2 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b3 */
    movsd   %xmm5, 32(%rsp)

    /* tau = |b1 - b3| */
    movsd   16(%rsp), %xmm5   /* b1 */
    movsd   32(%rsp), %xmm7   /* b3 */
    movsd   %xmm5, %xmm6
    subsd   %xmm7, %xmm6
    movq    .Labsmask(%rip), %rax
    movq    %rax, %xmm9
    andpd   %xmm9, %xmm6               /* tau */
    movsd   %xmm6, 40(%rsp)

    /* --- right face: d = (0.1, 0.6, 0.3) --- */
    movsd   16(%rsp), %xmm9       /* b1 */
    addsd   .Leps(%rip), %xmm9
    movsd   40(%rsp), %xmm10      /* tau */
    divsd   %xmm9, %xmm10
    addsd   .Lone(%rip), %xmm10   /* c1 */
    mulsd   .Ld1r(%rip), %xmm10   /* a1 */

    movsd   24(%rsp), %xmm11      /* b2 */
    addsd   .Leps(%rip), %xmm11
    movsd   40(%rsp), %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lone(%rip), %xmm12   /* c2 */
    mulsd   .Ld2r(%rip), %xmm12   /* a2 */

    movsd   32(%rsp), %xmm13      /* b3 */
    addsd   .Leps(%rip), %xmm13
    movsd   40(%rsp), %xmm14
    divsd   %xmm13, %xmm14
    addsd   .Lone(%rip), %xmm14   /* c3 */
    mulsd   .Ld3r(%rip), %xmm14   /* a3 */

    movsd   %xmm10, %xmm15
    addsd   %xmm12, %xmm15
    addsd   %xmm14, %xmm15        /* sum of a's */

    movsd   %xmm10, %xmm9
    divsd   %xmm15, %xmm9          /* w1 */
    movsd   %xmm12, %xmm10
    divsd   %xmm15, %xmm10         /* w2 */
    movsd   %xmm14, %xmm11
    divsd   %xmm15, %xmm11         /* w3 */

    /* r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6 */
    movsd   %xmm0, %xmm12
    mulsd   .Ltwo(%rip), %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .Lseven(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Leleven(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .Lsixth(%rip), %xmm12
    mulsd   %xmm9, %xmm12           /* term1 */

    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13          /* -s1 */
    movsd   %xmm2, %xmm14
    mulsd   .Lfive(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Ltwo(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lsixth(%rip), %xmm13
    mulsd   %xmm10, %xmm13           /* term2 */
    addsd   %xmm13, %xmm12

    movsd   %xmm2, %xmm13
    mulsd   .Ltwo(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lfive(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm4, %xmm13
    mulsd   .Lsixth(%rip), %xmm13
    mulsd   %xmm11, %xmm13            /* term3 */
    addsd   %xmm13, %xmm12             /* r (weno) */
    movsd   %xmm12, 48(%rsp)

    /* --- left face: d = (0.3, 0.6, 0.1) --- */
    movsd   16(%rsp), %xmm9       /* b1 */
    addsd   .Leps(%rip), %xmm9
    movsd   40(%rsp), %xmm10      /* tau */
    divsd   %xmm9, %xmm10
    addsd   .Lone(%rip), %xmm10   /* c1 */
    mulsd   .Ld1l(%rip), %xmm10   /* a1 */

    movsd   24(%rsp), %xmm11      /* b2 */
    addsd   .Leps(%rip), %xmm11
    movsd   40(%rsp), %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lone(%rip), %xmm12   /* c2 */
    mulsd   .Ld2l(%rip), %xmm12   /* a2 */

    movsd   32(%rsp), %xmm13      /* b3 */
    addsd   .Leps(%rip), %xmm13
    movsd   40(%rsp), %xmm14
    divsd   %xmm13, %xmm14
    addsd   .Lone(%rip), %xmm14   /* c3 */
    mulsd   .Ld3l(%rip), %xmm14   /* a3 */

    movsd   %xmm10, %xmm15
    addsd   %xmm12, %xmm15
    addsd   %xmm14, %xmm15        /* sum of a's */

    movsd   %xmm10, %xmm9
    divsd   %xmm15, %xmm9          /* w1 */
    movsd   %xmm12, %xmm10
    divsd   %xmm15, %xmm10         /* w2 */
    movsd   %xmm14, %xmm11
    divsd   %xmm15, %xmm11         /* w3 */

    /* l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6 */
    xorpd   %xmm12, %xmm12
    subsd   %xmm0, %xmm12          /* -s0 */
    movsd   %xmm1, %xmm13
    mulsd   .Lfive(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Ltwo(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .Lsixth(%rip), %xmm12
    mulsd   %xmm9, %xmm12            /* term1 */

    movsd   %xmm1, %xmm13
    mulsd   .Ltwo(%rip), %xmm13
    movsd   %xmm2, %xmm14
    mulsd   .Lfive(%rip), %xmm14
    addsd   %xmm14, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   .Lsixth(%rip), %xmm13
    mulsd   %xmm10, %xmm13            /* term2 */
    addsd   %xmm13, %xmm12

    movsd   %xmm2, %xmm13
    mulsd   .Leleven(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lseven(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    mulsd   .Ltwo(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lsixth(%rip), %xmm13
    mulsd   %xmm11, %xmm13             /* term3 */
    addsd   %xmm13, %xmm12              /* l (weno) in xmm12 */

    /* blend: r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    movsd   56(%rsp), %xmm8        /* f */
    movsd   .Lone(%rip), %xmm9
    subsd   %xmm8, %xmm9           /* 1-f */

    movsd   48(%rsp), %xmm10       /* r (weno) */
    mulsd   %xmm8, %xmm10          /* f*r */
    movsd   %xmm2, %xmm11
    mulsd   %xmm9, %xmm11          /* (1-f)*s2 */
    addsd   %xmm11, %xmm10         /* r_final */

    mulsd   %xmm8, %xmm12          /* f*l */
    movsd   %xmm2, %xmm13
    mulsd   %xmm9, %xmm13          /* (1-f)*s2 */
    addsd   %xmm13, %xmm12         /* l_final */

    /* monotonicity check: if (r-s2)*(s2-l) <= 0 -> r=s2, l=s2 */
    movsd   %xmm10, %xmm14
    subsd   %xmm2, %xmm14          /* r - s2 */
    movsd   %xmm2, %xmm15
    subsd   %xmm12, %xmm15         /* s2 - l */
    mulsd   %xmm15, %xmm14         /* product */

    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm14
    ja      .Lstore
    movsd   %xmm2, %xmm10
    movsd   %xmm2, %xmm12

.Lstore:
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r11, %rax
    movsd   %xmm10, (%rbx, %rax, 8)   /* qp */
    movsd   %xmm12, (%r14, %rax, 8)   /* qm */

    incq    %r11
    cmpq    $7, %r11
    jl      .Lloop_v

    /* clamp density(v=0) and pressure(v=4) for cell i */
    movq    %r9, %rax
    imulq   $7, %rax, %rax

    movsd   (%rbx, %rax, 8), %xmm0
    maxsd   0(%rsp), %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    movsd   (%r14, %rax, 8), %xmm0
    maxsd   0(%rsp), %xmm0
    movsd   %xmm0, (%r14, %rax, 8)

    movsd   32(%rbx, %rax, 8), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx, %rax, 8)
    movsd   32(%r14, %rax, 8), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%r14, %rax, 8)

    incq    %r9
    cmpq    %r15, %r9
    jl      .Lloop_i

.Ldone:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lone:      .double 1.0
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lfive:     .double 5.0
.Lseven:    .double 7.0
.Leleven:   .double 11.0
.Lquarter:  .double 0.25
.Lc1312:    .double 1.0833333333333333  /* 13/12 */
.Lsixth:    .double 0.16666666666666666
.Leps:      .double 1e-36
.Ld1r:      .double 0.1
.Ld2r:      .double 0.6
.Ld3r:      .double 0.3
.Ld1l:      .double 0.3
.Ld2l:      .double 0.6
.Ld3l:      .double 0.1
.Labsmask:  .quad 0x7FFFFFFFFFFFFFFF
