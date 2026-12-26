/* spark_weno: fifth-order WENO-Z reconstruction
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q      (7 doubles per cell, cells -2 .. n+1, base = cell -2)
 * rdx = flat   (n doubles)
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm     (7*n doubles)
 * r8  = qp     (7*n doubles)
 *
 * Scalar double implementation (SSE2/AVX), one variable at a time.
 */

    .text
    .globl spark_weno
    .type  spark_weno, @function

spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    /* keep smalldens / smallpres in callee-stable registers */
    vmovapd %xmm0, %xmm14          /* smalldens */
    vmovapd %xmm1, %xmm15          /* smallpres */

    /* r9 = cell index i */
    xor     %r9, %r9

    /* r10 = pointer to q of cell i-2  == q + 7*(i+2-2) = q + 7*i doubles */
    mov     %rsi, %r10

    /* r11 = pointer to qm of cell i, rbx = pointer to qp of cell i */
    mov     %rcx, %r11
    mov     %r8,  %rbx

.Lcell_loop:
    /* load flat[i] -> xmm13, and 1-flat[i] -> xmm12 */
    vmovsd  (%rdx), %xmm13
    vmovsd  .Lone(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12

    /* r12 = variable counter v = 0..6 */
    xor     %r12, %r12

.Lvar_loop:
    /* s0..s4 = q[7*(i-2+k)+v] for k=0..4
       r10 points at cell (i-2) variable 0; stride between cells = 56 bytes */
    lea     (%r10,%r12,8), %r13

    vmovsd  0(%r13),   %xmm0       /* s0 */
    vmovsd  56(%r13),  %xmm1       /* s1 */
    vmovsd  112(%r13), %xmm2       /* s2 */
    vmovsd  168(%r13), %xmm3       /* s3 */
    vmovsd  224(%r13), %xmm4       /* s4 */

    /* ---------------- smoothness indicators ---------------- */

    /* b1 = 13/12*(s0 - 2 s1 + s2)^2 + 1/4*(s0 - 4 s1 + 3 s2)^2 */
    vaddsd  %xmm1, %xmm1, %xmm5    /* 2 s1 */
    vsubsd  %xmm5, %xmm0, %xmm5    /* s0 - 2 s1 */
    vaddsd  %xmm2, %xmm5, %xmm5    /* d1 = s0 - 2 s1 + s2 */
    vmulsd  %xmm5, %xmm5, %xmm5    /* d1^2 */

    vmovsd  .Lfour(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6    /* 4 s1 */
    vsubsd  %xmm6, %xmm0, %xmm6    /* s0 - 4 s1 */
    vmovsd  .Lthree(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7    /* 3 s2 */
    vaddsd  %xmm7, %xmm6, %xmm6    /* e1 */
    vmulsd  %xmm6, %xmm6, %xmm6    /* e1^2 */

    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lquarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8    /* xmm8 = b1 */

    /* b2 = 13/12*(s1 - 2 s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    vaddsd  %xmm2, %xmm2, %xmm5    /* 2 s2 */
    vsubsd  %xmm5, %xmm1, %xmm5    /* s1 - 2 s2 */
    vaddsd  %xmm3, %xmm5, %xmm5    /* d2 */
    vmulsd  %xmm5, %xmm5, %xmm5

    vsubsd  %xmm3, %xmm1, %xmm6    /* s1 - s3 */
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lquarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9    /* xmm9 = b2 */

    /* b3 = 13/12*(s2 - 2 s3 + s4)^2 + 1/4*(3 s2 - 4 s3 + s4)^2 */
    vaddsd  %xmm3, %xmm3, %xmm5    /* 2 s3 */
    vsubsd  %xmm5, %xmm2, %xmm5    /* s2 - 2 s3 */
    vaddsd  %xmm4, %xmm5, %xmm5    /* d3 */
    vmulsd  %xmm5, %xmm5, %xmm5

    vmovsd  .Lthree(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6    /* 3 s2 */
    vmovsd  .Lfour(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7    /* 4 s3 */
    vsubsd  %xmm7, %xmm6, %xmm6    /* 3 s2 - 4 s3 */
    vaddsd  %xmm4, %xmm6, %xmm6    /* e3 */
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .Lc1312(%rip), %xmm5, %xmm5
    vmulsd  .Lquarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10   /* xmm10 = b3 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .Labsmask(%rip), %xmm11, %xmm11   /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    vmovsd  .Leps(%rip), %xmm7
    vmovsd  .Lone(%rip), %xmm6

    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8    /* c1 */

    vaddsd  %xmm7, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9    /* c2 */

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10  /* c3 */

    /* ---------------- candidate polynomials ---------------- */
    /* p1r = (2 s0 - 7 s1 + 11 s2)/6 */
    vaddsd  %xmm0, %xmm0, %xmm5          /* 2 s0 */
    vmovsd  .Lseven(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .Leleven(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .Lsixth(%rip), %xmm5, %xmm5  /* xmm5 = p1r */

    /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
    vmovsd  .Lfive(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  .Lsixth(%rip), %xmm6, %xmm6  /* xmm6 = p2r */

    /* p3 = (2 s2 + 5 s3 - s4)/6 */
    vmovsd  .Lfive(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vmulsd  .Lsixth(%rip), %xmm7, %xmm7  /* xmm7 = p3r */

    /* right face: weights 0.1 c1, 0.6 c2, 0.3 c3 */
    vmulsd  .Lw01(%rip), %xmm8, %xmm1    /* a1 = 0.1 c1  (s1 dead now) */
    vmulsd  .Lw06(%rip), %xmm9, %xmm3    /* a2 = 0.6 c2  (s3 dead now) */
    vmulsd  .Lw03(%rip), %xmm10, %xmm0   /* a3 = 0.3 c3  (s0 dead now) */

    vmulsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5          /* numerator */
    vaddsd  %xmm3, %xmm1, %xmm6
    vaddsd  %xmm0, %xmm6, %xmm6          /* denominator */
    vdivsd  %xmm6, %xmm5, %xmm5          /* qr (raw right face) */

    /* mix with cell value: face = flat*face + (1-flat)*s2 */
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5          /* xmm5 = right face value */

    /* left face: reload s0,s1,s3 */
    vmovsd  0(%r13),   %xmm0             /* s0 */
    vmovsd  56(%r13),  %xmm1             /* s1 */
    vmovsd  168(%r13), %xmm3             /* s3 */

    /* m1 = (-s0 + 5 s1 + 2 s2)/6 */
    vmovsd  .Lfive(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmulsd  .Lsixth(%rip), %xmm6, %xmm6  /* m1 */

    /* m2 = (2 s1 + 5 s2 - s3)/6 */
    vmovsd  .Lfive(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vmulsd  .Lsixth(%rip), %xmm7, %xmm7  /* m2 */

    /* m3 = (11 s2 - 7 s3 + 2 s4)/6 */
    vmovsd  .Leleven(%rip), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  .Lseven(%rip), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .Lsixth(%rip), %xmm0, %xmm0  /* m3 */

    /* left weights: 0.3 c1, 0.6 c2, 0.1 c3 */
    vmulsd  .Lw03(%rip), %xmm8, %xmm1    /* a1 */
    vmulsd  .Lw06(%rip), %xmm9, %xmm3    /* a2 */
    vmulsd  .Lw01(%rip), %xmm10, %xmm4   /* a3 */

    vmulsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm0, %xmm6, %xmm6          /* numerator */
    vaddsd  %xmm3, %xmm1, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7          /* denominator */
    vdivsd  %xmm7, %xmm6, %xmm6          /* ql (raw left face) */

    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6          /* xmm6 = left face value */

    /* monotonicity check: (right - s2)*(s2 - left) <= 0  -> both = s2 */
    vsubsd  %xmm2, %xmm5, %xmm0          /* right - s2 */
    vsubsd  %xmm6, %xmm2, %xmm1          /* s2 - left */
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    /* if !(prod > 0) -> use s2 ; this also covers NaN */
    vcmpnltsd %xmm0, %xmm1, %xmm7        /* mask = !(0 < prod) = prod<=0 or NaN */
    vblendvpd %xmm7, %xmm2, %xmm5, %xmm5
    vblendvpd %xmm7, %xmm2, %xmm6, %xmm6

    /* store: qm[7*i+v] = left face, qp[7*i+v] = right face */
    vmovsd  %xmm6, (%r11,%r12,8)
    vmovsd  %xmm5, (%rbx,%r12,8)

    inc     %r12
    cmp     $7, %r12
    jl      .Lvar_loop

    /* ---- floors: density (v=0) >= smalldens, pressure (v=4) >= smallpres ---- */
    vmovsd  (%r11), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    vmovsd  (%rbx), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    vmovsd  32(%r11), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r11)
    vmovsd  32(%rbx), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rbx)

    /* advance pointers */
    add     $56, %r10          /* next cell's q base (cell i-1 becomes i-2) */
    add     $56, %r11          /* qm += 7 doubles */
    add     $56, %rbx          /* qp += 7 doubles */
    add     $8,  %rdx          /* flat += 1 */
    inc     %r9
    cmp     %rdi, %r9
    jl      .Lcell_loop

.Ldone:
    vzeroupper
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
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lfive:
    .double 5.0
.Lseven:
    .double 7.0
.Leleven:
    .double 11.0
.Lquarter:
    .double 0.25
.Lsixth:
    .double 0.16666666666666666
.Lc1312:
    .double 1.0833333333333333
.Leps:
    .double 1e-36
.Lw01:
    .double 0.1
.Lw06:
    .double 0.6
.Lw03:
    .double 0.3

    .section .note.GNU-stack,"",@progbits
