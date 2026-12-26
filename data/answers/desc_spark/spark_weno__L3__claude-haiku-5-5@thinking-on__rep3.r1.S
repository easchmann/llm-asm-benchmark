/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * SysV AMD64 arguments:
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Register use inside the loops:
 *   r9  = n
 *   r10 = i (cell index, 0..n-1)
 *   r11 = v (variable index, 0..6)
 *   r12 = q + 56*i   (pointer to cell i-2 in the padded array, i.e. s0)
 *   r13 = 7*i        (base index into qm / qp)
 *
 * Stack slots (rsp-relative):
 *   0(%rsp)  right-face value R (saved while the left face is computed)
 *   8(%rsp)  smalldens
 *   16(%rsp) smallpres
 *
 * s0..s4 live in xmm2..xmm6 for the duration of one variable.
 * c1..c3 live in xmm7..xmm9.
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

spark_weno:
    push    %r12
    push    %r13
    sub     $24, %rsp

    movsd   %xmm0, 8(%rsp)          /* smalldens */
    movsd   %xmm1, 16(%rsp)         /* smallpres */

    mov     %rdi, %r9               /* n */
    test    %r9, %r9
    jle     .Ldone

    xor     %r10, %r10              /* i = 0 */
    xor     %r13, %r13              /* 7*i = 0 */
    mov     %rsi, %r12              /* q + 56*i */

.Lcell:
    xor     %r11, %r11              /* v = 0 */

.Lvar:
    /* load stencil s0..s4 (cells i..i+4 in padded indexing) */
    movsd   (%r12,%r11,8), %xmm2        /* s0 */
    movsd   56(%r12,%r11,8), %xmm3      /* s1 */
    movsd   112(%r12,%r11,8), %xmm4     /* s2 */
    movsd   168(%r12,%r11,8), %xmm5     /* s3 */
    movsd   224(%r12,%r11,8), %xmm6     /* s4 */

    /* b1 -> xmm7 */
    /* A1 = s0 - 2 s1 + s2 -> xmm10 */
    movapd  %xmm2, %xmm10
    movapd  %xmm3, %xmm12
    mulsd   K_2(%rip), %xmm12
    subsd   %xmm12, %xmm10
    addsd   %xmm4, %xmm10
    /* B1 = s0 - 4 s1 + 3 s2 -> xmm12 */
    movapd  %xmm3, %xmm11
    mulsd   K_4(%rip), %xmm11
    movapd  %xmm2, %xmm12
    subsd   %xmm11, %xmm12
    movapd  %xmm4, %xmm11
    mulsd   K_3(%rip), %xmm11
    addsd   %xmm11, %xmm12
    /* b1 = 13/12 A1^2 + 1/4 B1^2 */
    movapd  %xmm10, %xmm7
    mulsd   %xmm10, %xmm7
    mulsd   K_1312(%rip), %xmm7
    mulsd   %xmm12, %xmm12
    mulsd   K_025(%rip), %xmm12
    addsd   %xmm12, %xmm7

    /* b2 -> xmm8 */
    /* A2 = s1 - 2 s2 + s3 -> xmm10 */
    movapd  %xmm3, %xmm10
    movapd  %xmm4, %xmm12
    mulsd   K_2(%rip), %xmm12
    subsd   %xmm12, %xmm10
    addsd   %xmm5, %xmm10
    /* B2 = s1 - s3 -> xmm12 */
    movapd  %xmm3, %xmm12
    subsd   %xmm5, %xmm12
    /* b2 = 13/12 A2^2 + 1/4 B2^2 */
    movapd  %xmm10, %xmm8
    mulsd   %xmm10, %xmm8
    mulsd   K_1312(%rip), %xmm8
    mulsd   %xmm12, %xmm12
    mulsd   K_025(%rip), %xmm12
    addsd   %xmm12, %xmm8

    /* b3 -> xmm9 */
    /* A3 = s2 - 2 s3 + s4 -> xmm10 */
    movapd  %xmm4, %xmm10
    movapd  %xmm5, %xmm12
    mulsd   K_2(%rip), %xmm12
    subsd   %xmm12, %xmm10
    addsd   %xmm6, %xmm10
    /* B3 = 3 s2 - 4 s3 + s4 -> xmm12 */
    movapd  %xmm4, %xmm12
    mulsd   K_3(%rip), %xmm12
    movapd  %xmm5, %xmm11
    mulsd   K_4(%rip), %xmm11
    subsd   %xmm11, %xmm12
    addsd   %xmm6, %xmm12
    /* b3 = 13/12 A3^2 + 1/4 B3^2 */
    movapd  %xmm10, %xmm9
    mulsd   %xmm10, %xmm9
    mulsd   K_1312(%rip), %xmm9
    mulsd   %xmm12, %xmm12
    mulsd   K_025(%rip), %xmm12
    addsd   %xmm12, %xmm9

    /* tau = |b1 - b3| -> xmm10 */
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10           /* b1 - b3 */
    movapd  %xmm9, %xmm12
    subsd   %xmm7, %xmm12           /* b3 - b1 */
    maxsd   %xmm12, %xmm10          /* tau = max(b1-b3, b3-b1) */

    /* c_k = 1 + tau / (b_k + eps), overwriting b_k */
    movapd  %xmm7, %xmm11
    addsd   K_EPS(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   K_1(%rip), %xmm12
    movapd  %xmm12, %xmm7          /* c1 */

    movapd  %xmm8, %xmm11
    addsd   K_EPS(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   K_1(%rip), %xmm12
    movapd  %xmm12, %xmm8          /* c2 */

    movapd  %xmm9, %xmm11
    addsd   K_EPS(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   K_1(%rip), %xmm12
    movapd  %xmm12, %xmm9          /* c3 */

    /* ================= RIGHT FACE ================= */
    /* wR1 = 0.1 c1 (xmm10), wR2 = 0.6 c2 (xmm11), wR3 = 0.3 c3 (xmm12) */
    movapd  %xmm7, %xmm10
    mulsd   K_01(%rip), %xmm10
    movapd  %xmm8, %xmm11
    mulsd   K_06(%rip), %xmm11
    movapd  %xmm9, %xmm12
    mulsd   K_03(%rip), %xmm12
    /* xmm13 = 6 * (wR1 + wR2 + wR3) */
    movapd  %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    mulsd   K_6(%rip), %xmm13

    /* N0 = 2 s0 - 7 s1 + 11 s2 ; accumulate wR1*N0 into xmm0 */
    movapd  %xmm2, %xmm1
    mulsd   K_2(%rip), %xmm1
    movapd  %xmm3, %xmm14
    mulsd   K_7(%rip), %xmm14
    subsd   %xmm14, %xmm1
    movapd  %xmm4, %xmm14
    mulsd   K_11(%rip), %xmm14
    addsd   %xmm14, %xmm1
    mulsd   %xmm10, %xmm1
    movapd  %xmm1, %xmm0

    /* N1 = -s1 + 5 s2 + 2 s3 ; accumulate wR2*N1 */
    movapd  %xmm4, %xmm1
    mulsd   K_5(%rip), %xmm1
    movapd  %xmm3, %xmm14
    subsd   %xmm14, %xmm1
    movapd  %xmm5, %xmm14
    mulsd   K_2(%rip), %xmm14
    addsd   %xmm14, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0

    /* N2 = 2 s2 + 5 s3 - s4 ; accumulate wR3*N2 */
    movapd  %xmm4, %xmm1
    mulsd   K_2(%rip), %xmm1
    movapd  %xmm5, %xmm14
    mulsd   K_5(%rip), %xmm14
    addsd   %xmm14, %xmm1
    movapd  %xmm6, %xmm14
    subsd   %xmm14, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0

    /* R = NR / (6 SR) */
    divsd   %xmm13, %xmm0

    /* blend: R = f*R + (1-f)*s2 */
    movsd   (%rdx,%r10,8), %xmm14   /* f = flat[i] */
    mulsd   %xmm14, %xmm0
    movsd   K_1(%rip), %xmm15
    subsd   %xmm14, %xmm15          /* 1 - f */
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm0, 0(%rsp)          /* save R */

    /* ================= LEFT FACE ================= */
    /* wL1 = 0.3 c1 (xmm10), wL2 = 0.6 c2 (xmm11), wL3 = 0.1 c3 (xmm12) */
    movapd  %xmm7, %xmm10
    mulsd   K_03(%rip), %xmm10
    movapd  %xmm8, %xmm11
    mulsd   K_06(%rip), %xmm11
    movapd  %xmm9, %xmm12
    mulsd   K_01(%rip), %xmm12
    /* xmm13 = 6 * (wL1 + wL2 + wL3) */
    movapd  %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    mulsd   K_6(%rip), %xmm13

    /* M0 = -s0 + 5 s1 + 2 s2 ; accumulate wL1*M0 */
    movapd  %xmm3, %xmm1
    mulsd   K_5(%rip), %xmm1
    movapd  %xmm4, %xmm14
    mulsd   K_2(%rip), %xmm14
    addsd   %xmm14, %xmm1
    movapd  %xmm2, %xmm14
    subsd   %xmm14, %xmm1
    mulsd   %xmm10, %xmm1
    movapd  %xmm1, %xmm0

    /* M1 = 2 s1 + 5 s2 - s3 ; accumulate wL2*M1 */
    movapd  %xmm3, %xmm1
    mulsd   K_2(%rip), %xmm1
    movapd  %xmm4, %xmm14
    mulsd   K_5(%rip), %xmm14
    addsd   %xmm14, %xmm1
    movapd  %xmm5, %xmm14
    subsd   %xmm14, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0

    /* M2 = 11 s2 - 7 s3 + 2 s4 ; accumulate wL3*M2 */
    movapd  %xmm4, %xmm1
    mulsd   K_11(%rip), %xmm1
    movapd  %xmm5, %xmm14
    mulsd   K_7(%rip), %xmm14
    subsd   %xmm14, %xmm1
    movapd  %xmm6, %xmm14
    mulsd   K_2(%rip), %xmm14
    addsd   %xmm14, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0

    /* L = NL / (6 SL) */
    divsd   %xmm13, %xmm0

    /* blend: L = f*L + (1-f)*s2 */
    movsd   (%rdx,%r10,8), %xmm14   /* f */
    mulsd   %xmm14, %xmm0
    movsd   K_1(%rip), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm0           /* xmm0 = L */

    /* ================= monotonicity limiter ================= */
    /* if (R - s2) * (s2 - L) <= 0 then R = L = s2 */
    movsd   0(%rsp), %xmm1          /* R */
    subsd   %xmm4, %xmm1            /* R - s2 */
    movapd  %xmm4, %xmm15
    subsd   %xmm0, %xmm15           /* s2 - L */
    mulsd   %xmm15, %xmm1
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm1
    jbe     .Lclamp
    movsd   0(%rsp), %xmm1          /* R */
    jmp     .Lstore
.Lclamp:
    movapd  %xmm4, %xmm0            /* L = s2 */
    movapd  %xmm4, %xmm1            /* R = s2 */
.Lstore:
    /* ================= positivity floors ================= */
    /* variable 0 = density, variable 4 = pressure */
    cmpq    $0, %r11
    jne     .Lnot_density
    maxsd   8(%rsp), %xmm0
    maxsd   8(%rsp), %xmm1
    jmp     .Lfloor_done
.Lnot_density:
    cmpq    $4, %r11
    jne     .Lfloor_done
    maxsd   16(%rsp), %xmm0
    maxsd   16(%rsp), %xmm1
.Lfloor_done:

    /* ================= store ================= */
    lea     (%r13,%r11), %rax       /* 7*i + v */
    movsd   %xmm0, (%rcx,%rax,8)    /* qm */
    movsd   %xmm1, (%r8,%rax,8)     /* qp */

    inc     %r11
    cmp     $7, %r11
    jb      .Lvar

    add     $56, %r12               /* next cell */
    add     $7, %r13
    inc     %r10
    cmp     %r9, %r10
    jb      .Lcell

.Ldone:
    add     $24, %rsp
    pop     %r13
    pop     %r12
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .balign 8
K_1:    .double 1.0
K_2:    .double 2.0
K_3:    .double 3.0
K_4:    .double 4.0
K_5:    .double 5.0
K_6:    .double 6.0
K_7:    .double 7.0
K_11:   .double 11.0
K_1312: .double 1.0833333333333333     /* 13/12 */
K_025:  .double 0.25
K_EPS:  .double 1e-36
K_01:   .double 0.1
K_03:   .double 0.3
K_06:   .double 0.6

    .section .note.GNU-stack,"",@progbits
