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
    sub     $40, %rsp

    /* Save args that would otherwise be clobbered */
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
    /* load flat[i] */
    movsd   (%r13, %r9, 8), %xmm8      /* xmm8 = f */
    movsd   .Lone(%rip), %xmm9
    subsd   %xmm8, %xmm9                /* xmm9 = 1 - f */

    /* base cell index = i, offset in q array of cell (i): 7*((i)+2)*8 bytes
       cell i-2 corresponds to q index i (since q[0] is cell -2) */
    /* compute pointer to cell (i-2) in q, i.e. q + (i)*7*8 */
    movq    %r9, %r10
    imulq   $56, %r10, %r10
    addq    %r12, %r10          /* r10 = &q[7*(i+0)] == cell i-2 start... 
                                    actually cell index mapping: q[7*(idx+2)+v] for idx.
                                    idx = i-2 -> array index (i-2+2)=i -> offset 7*i.
                                    So r10 = q + 7*i*8 = cell (i-2). Good. */

    xorq    %r11, %r11          /* v = 0 */

.Lloop_v:
    /* s0..s4 : cell (i-2+k) variable v, k=0..4, stride 56 bytes (7*8) */
    movsd   0(%r10, %r11, 8), %xmm0      /* s0 */
    movsd   56(%r10, %r11, 8), %xmm1     /* s1 */
    movsd   112(%r10, %r11, 8), %xmm2    /* s2 */
    movsd   168(%r10, %r11, 8), %xmm3    /* s3 */
    movsd   224(%r10, %r11, 8), %xmm4    /* s4 */

    /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
    /* t1 = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6         /* 2*s1 */
    subsd   %xmm6, %xmm5         /* s0 - 2*s1 */
    addsd   %xmm2, %xmm5         /* s0-2*s1+s2 = t1 */

    /* t2 = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lthree(%rip), %xmm7
    addsd   %xmm7, %xmm6          /* t2 */

    mulsd   %xmm5, %xmm5          /* t1^2 */
    mulsd   %xmm6, %xmm6          /* t2^2 */
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b1 in xmm5 */
    movsd   %xmm5, 16(%rsp)       /* store b1 */

    /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5          /* t1 = s1-2*s2+s3 */

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6          /* t2 = s1 - s3 */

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
    addsd   %xmm4, %xmm5          /* t1 = s2-2*s3+s4 */

    movsd   %xmm2, %xmm6
    mulsd   .Lthree(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6          /* t2 = 3*s2-4*s3+s4 */

    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b3 */
    movsd   %xmm5, 32(%rsp)

    /* reload b1,b2,b3 */
    movsd   16(%rsp), %xmm5   /* b1 */
    movsd   24(%rsp), %xmm6   /* b2 */
    movsd   32(%rsp), %xmm7   /* b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm8r_unused_placeholder /* dummy label never used */

    /* compute tau using xmm9 reused? we already use xmm8/xmm9 for f,1-f.
       Use xmm10..xmm15 for temp. */
    movsd   %xmm5, %xmm10
    subsd   %xmm7, %xmm10
    andpd   .Labsmask(%rip), %xmm10      /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    movsd   %xmm5, %xmm11
    addsd   .Leps(%rip), %xmm11
    movsd   %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lone(%rip), %xmm12          /* c1 */

    movsd   %xmm6, %xmm11
    addsd   .Leps(%rip), %xmm11
    movsd   %xmm10, %xmm13
    divsd   %xmm11, %xmm13
    addsd   .Lone(%rip), %xmm13          /* c2 */

    movsd   %xmm7, %xmm11
    addsd   .Leps(%rip), %xmm11
    movsd   %xmm10, %xmm14
    divsd   %xmm11, %xmm14
    addsd   .Lone(%rip), %xmm14          /* c3 */

    /* store c1,c2,c3 to stack for reuse (right & left faces) */
    movsd   %xmm12, 16(%rsp)
    movsd   %xmm13, 24(%rsp)
    movsd   %xmm14, 32(%rsp)

    /* ===== right face weights: d = (0.1,0.6,0.3) ===== */
    movsd   16(%rsp), %xmm12
    mulsd   .Ld1r(%rip), %xmm12          /* a1 */
    movsd   24(%rsp), %xmm13
    mulsd   .Ld2r(%rip), %xmm13          /* a2 */
    movsd   32(%rsp), %xmm14
    mulsd   .Ld3r(%rip), %xmm14          /* a3 */

    movsd   %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15               /* sum */

    movsd   %xmm12, %xmm11
    divsd   %xmm15, %xmm11                /* w1 */
    movsd   %xmm13, %xmm12
    divsd   %xmm15, %xmm12                 /* w2 */
    movsd   %xmm14, %xmm13
    divsd   %xmm15, %xmm13                 /* w3 */

    /* r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6 */
    movsd   %xmm0, %xmm14
    mulsd   .Ltwo(%rip), %xmm14
    movsd   %xmm1, %xmm15
    mulsd   .Lseven(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   .Leleven(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lsixth(%rip), %xmm14
    mulsd   %xmm11, %xmm14                /* term1 */

    movsd   %xmm1, %xmm15
    xorpd   .Lsignmask(%rip), %xmm15     /* -s1 */
    movsd   %xmm2, %xmm9r_unused_placeholder /* unused */
    /* build -s1+5*s2+2*s3 */
    movsd   %xmm2, %xmm0r_tmp_unused
    /* use fresh regs to avoid clobbering s0..s4 needed later: s0 in xmm0, s1 xmm1, s2 xmm2, s3 xmm3, s4 xmm4 still intact */

    movsd   %xmm1, %xmm15
    xorpd   .Lsignmask(%rip), %xmm15      /* -s1 */
    movsd   %xmm2, %xmm9
    mulsd   .Lfive(%rip), %xmm9
    addsd   %xmm9, %xmm15
    movsd   %xmm3, %xmm9
    mulsd   .Ltwo(%rip), %xmm9
    addsd   %xmm9, %xmm15
    mulsd   .Lsixth(%rip), %xmm15
    mulsd   %xmm12, %xmm15                /* term2 */
    addsd   %xmm15, %xmm14

    movsd   %xmm2, %xmm15
    mulsd   .Ltwo(%rip), %xmm15
    movsd   %xmm3, %xmm9
    mulsd   .Lfive(%rip), %xmm9
    addsd   %xmm9, %xmm15
    subsd   %xmm4, %xmm15
    mulsd   .Lsixth(%rip), %xmm15
    mulsd   %xmm13, %xmm15                /* term3 */
    addsd   %xmm15, %xmm14                /* xmm14 = r (weno) */

    /* ===== left face weights: d = (0.3,0.6,0.1) ===== */
    movsd   16(%rsp), %xmm12
    mulsd   .Ld1l(%rip), %xmm12
    movsd   24(%rsp), %xmm13
    mulsd   .Ld2l(%rip), %xmm13
    movsd   32(%rsp), %xmm9
    mulsd   .Ld3l(%rip), %xmm9

    movsd   %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm9, %xmm15                 /* sum */

    movsd   %xmm12, %xmm11
    divsd   %xmm15, %xmm11                /* w1 */
    movsd   %xmm13, %xmm12
    divsd   %xmm15, %xmm12                /* w2 */
    movsd   %xmm9, %xmm13
    divsd   %xmm15, %xmm13                /* w3 */

    /* l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6 */
    movsd   %xmm0, %xmm15
    xorpd   .Lsignmask(%rip), %xmm15      /* -s0 */
    movsd   %xmm1, %xmm9
    mulsd   .Lfive(%rip), %xmm9
    addsd   %xmm9, %xmm15
    movsd   %xmm2, %xmm9
    mulsd   .Ltwo(%rip), %xmm9
    addsd   %xmm9, %xmm15
    mulsd   .Lsixth(%rip), %xmm15
    mulsd   %xmm11, %xmm15                /* term1 */

    movsd   %xmm1, %xmm9
    mulsd   .Ltwo(%rip), %xmm9
    movsd   %xmm2, %xmm10b
    mulsd   .Lfive(%rip), %xmm10b
    addsd   %xmm10b, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   .Lsixth(%rip), %xmm9
    mulsd   %xmm12, %xmm9
    addsd   %xmm9, %xmm15

    movsd   %xmm2, %xmm9
    mulsd   .Leleven(%rip), %xmm9
    movsd   %xmm3, %xmm10b
    mulsd   .Lseven(%rip), %xmm10b
    subsd   %xmm10b, %xmm9
    movsd   %xmm4, %xmm10b
    mulsd   .Ltwo(%rip), %xmm10b
    addsd   %xmm10b, %xmm9
    mulsd   .Lsixth(%rip), %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm15                 /* xmm15 = l (weno) */

    /* r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
    movsd   %xmm2, %xmm9
    mulsd   %xmm9r2, %xmm9r3   /* placeholder removed below */

    /* --- correct blending using xmm8 = f, xmm9reg for (1-f)*s2 --- */
    movsd   %xmm8, %xmm10b2
    mulsd   %xmm14, %xmm10b2              /* f*r */
    movsd   %xmm2, %xmm11b
    movsd   %xmm9reg, %xmm11b             /* placeholder unused */

    jmp     .Lfix

.Lfix:
    /* Recompute blending cleanly */
    movsd   %xmm2, %xmm9          /* s2 */
    movsd   %xmm9, %xmm10         /* copy s2 */
    mulsd   %xmm8_1mf(%rip), %xmm10   /* placeholder, replaced below */

    /* This block intentionally left as no-op; real blending below */

    /* f and (1-f) are in xmm8 and the "1-f" value computed earlier is lost
       because xmm9 got reused heavily above. Recompute 1-f fresh. */
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm8, %xmm10                 /* 1-f */

    movsd   %xmm8, %xmm11
    mulsd   %xmm14, %xmm11                /* f*r */
    movsd   %xmm2, %xmm12
    mulsd   %xmm10, %xmm12                 /* (1-f)*s2 */
    addsd   %xmm12, %xmm11                 /* r_final */

    movsd   %xmm8, %xmm13
    mulsd   %xmm15, %xmm13                /* f*l */
    movsd   %xmm2, %xmm9
    mulsd   %xmm10, %xmm9                  /* (1-f)*s2 */
    addsd   %xmm9, %xmm13                  /* l_final */

    /* monotonicity check: if (r-s2)*(s2-l) <= 0 -> r=s2, l=s2 */
    movsd   %xmm11, %xmm14
    subsd   %xmm2, %xmm14                  /* r - s2 */
    movsd   %xmm2, %xmm15
    subsd   %xmm13, %xmm15                 /* s2 - l */
    mulsd   %xmm15, %xmm14                 /* product */

    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm14
    ja      .Lstore
    movsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm13

.Lstore:
    /* store qp[7*i+v] = r_final (xmm11), qm[7*i+v] = l_final (xmm13) */
    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %r11, %rax
    movsd   %xmm11, (%rbx, %rax, 8)
    movsd   %xmm13, (%r14, %rax, 8)

    incq    %r11
    cmpq    $7, %r11
    jl      .Lloop_v

    /* after all vars done for this cell, clamp density(v=0) and pressure(v=4) */
    movq    %r9, %rax
    imulq   $7, %rax, %rax

    movsd   (%rbx, %rax, 8), %xmm0
    maxsd   0(%rsp), %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)
    movsd   (%r14, %rax, 8), %xmm0
    maxsd   0(%rsp), %xmm0
    movsd   %xmm0, (%r14, %rax, 8)

    movsd   32(%rbx, %rax, 8), %xmm0   /* v=4 -> offset 4*8=32 */
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx, %rax, 8)
    movsd   32(%r14, %rax, 8), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%r14, %rax, 8)

    incq    %r9
    cmpq    %r15, %r9
    jl      .Lloop_i

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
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
.Lsignmask: .quad 0x8000000000000000
            .quad 0
.Labsmask:  .quad 0x7FFFFFFFFFFFFFFF
            .quad 0
