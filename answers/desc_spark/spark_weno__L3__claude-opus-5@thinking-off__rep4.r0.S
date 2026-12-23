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

    /* keep smalldens/smallpres in xmm14/xmm15 (scalar) */
    vmovsd  %xmm0, %xmm0, %xmm14          /* smalldens */
    vmovsd  %xmm1, %xmm1, %xmm15          /* smallpres */

    /* r12 = pointer to cell i-2 data = q + 7*(i-2+2) = q + 7*i doubles */
    mov     %rsi, %r12                    /* q base, advances by 56 per cell */
    mov     %rdx, %r13                    /* flat */
    mov     %rcx, %rbx                    /* qm */
    mov     %r8,  %r14                    /* qp */
    mov     %rdi, %r15                    /* loop counter = n */

.Lcell:
    /* ---- load flat[i] ---- */
    vmovsd  (%r13), %xmm13                /* fl */
    vmovsd  .LC_one(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12        /* 1 - fl */

    xor     %r9, %r9                      /* variable index v = 0 */

.Lvar:
    /* s0..s4 : q[7*(i-2+k) + v] for k=0..4  -> r12 + 56*k + 8*v */
    lea     (%r12,%r9,8), %r10
    vmovsd  0(%r10),   %xmm0              /* s0 */
    vmovsd  56(%r10),  %xmm1              /* s1 */
    vmovsd  112(%r10), %xmm2              /* s2 */
    vmovsd  168(%r10), %xmm3              /* s3 */
    vmovsd  224(%r10), %xmm4              /* s4 */

    /* ---------- beta1 ---------- */
    /* t = s0 - 2 s1 + s2 */
    vaddsd  %xmm1, %xmm1, %xmm5           /* 2 s1 */
    vsubsd  %xmm5, %xmm0, %xmm5           /* s0 - 2 s1 */
    vaddsd  %xmm2, %xmm5, %xmm5           /* t */
    vmulsd  %xmm5, %xmm5, %xmm5           /* t^2 */
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    /* u = s0 - 4 s1 + 3 s2 */
    vmovsd  .LC_4(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6           /* 4 s1 */
    vsubsd  %xmm6, %xmm0, %xmm6           /* s0 - 4 s1 */
    vmovsd  .LC_3(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7           /* 3 s2 */
    vaddsd  %xmm7, %xmm6, %xmm6           /* u */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8           /* b1 */

    /* ---------- beta2 ---------- */
    /* t = s1 - 2 s2 + s3 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    /* u = s1 - s3 */
    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9           /* b2 */

    /* ---------- beta3 ---------- */
    /* t = s2 - 2 s3 + s4 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    /* u = 3 s2 - 4 s3 + s4 */
    vmovsd  .LC_3(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6           /* 3 s2 */
    vmovsd  .LC_4(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7           /* 4 s3 */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6           /* u */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10          /* b3 */

    /* ---------- tau = |b1 - b3| ---------- */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .LC_absmask(%rip), %xmm11, %xmm11   /* tau */

    /* ---------- c_k = 1 + tau/(b_k + 1e-36) ---------- */
    vmovsd  .LC_eps(%rip), %xmm7
    vmovsd  .LC_one(%rip), %xmm6

    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8            /* c1 */

    vaddsd  %xmm7, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9            /* c2 */

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10          /* c3 */

    /* ---------- candidate polynomials ---------- */
    /* p1r = (2 s0 - 7 s1 + 11 s2)/6 */
    vaddsd  %xmm0, %xmm0, %xmm5            /* 2 s0 */
    vmovsd  .LC_7(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_11(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC_sixth(%rip), %xmm5, %xmm5  /* p1r */

    /* p2r = (-s1 + 5 s2 + 2 s3)/6 */
    vmovsd  .LC_5(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6            /* 5 s2 */
    vsubsd  %xmm1, %xmm6, %xmm6            /* -s1 + 5 s2 */
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6            /* + 2 s3 */
    vmulsd  .LC_sixth(%rip), %xmm6, %xmm6  /* p2r */

    /* p3r = (2 s2 + 5 s3 - s4)/6 */
    vmovsd  .LC_5(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7            /* 5 s3 */
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7            /* + 2 s2 */
    vsubsd  %xmm4, %xmm7, %xmm7            /* - s4 */
    vmulsd  .LC_sixth(%rip), %xmm7, %xmm7  /* p3r */

    /* weights for right face: 0.1 c1, 0.6 c2, 0.3 c3 */
    vmulsd  .LC_0_1(%rip), %xmm8,  %xmm12  /* w1 */
    vmulsd  .LC_0_6(%rip), %xmm9,  %xmm13  /* w2 */
    vmulsd  .LC_0_3(%rip), %xmm10, %xmm1   /* w3  (s1 dead now) */

    vmulsd  %xmm12, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm1,  %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5            /* numerator */
    vaddsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm1,  %xmm12, %xmm12         /* denominator */
    vdivsd  %xmm12, %xmm5, %xmm5           /* right face value (raw) */

    /* reload s1 (clobbered) */
    lea     (%r12,%r9,8), %r10
    vmovsd  56(%r10), %xmm1                /* s1 */

    /* p1l = (-s0 + 5 s1 + 2 s2)/6 */
    vmovsd  .LC_5(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmulsd  .LC_sixth(%rip), %xmm6, %xmm6  /* p1l */

    /* p2l = (2 s1 + 5 s2 - s3)/6 */
    vmovsd  .LC_5(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vmulsd  .LC_sixth(%rip), %xmm7, %xmm7  /* p2l */

    /* p3l = (11 s2 - 7 s3 + 2 s4)/6 */
    vmovsd  .LC_11(%rip), %xmm0            /* s0 dead now */
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  .LC_7(%rip), %xmm1             /* s1 dead now */
    vmulsd  %xmm3, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .LC_sixth(%rip), %xmm0, %xmm0  /* p3l */

    /* weights for left face: 0.3 c1, 0.6 c2, 0.1 c3 */
    vmulsd  .LC_0_3(%rip), %xmm8,  %xmm12
    vmulsd  .LC_0_6(%rip), %xmm9,  %xmm13
    vmulsd  .LC_0_1(%rip), %xmm10, %xmm11

    vmulsd  %xmm12, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vdivsd  %xmm12, %xmm6, %xmm6           /* left face value (raw) */

    /* ---------- flattening ---------- */
    vmovsd  (%r13), %xmm13                 /* fl */
    vmovsd  .LC_one(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12         /* 1 - fl */
    vmulsd  %xmm12, %xmm2, %xmm11          /* (1-fl)*s2 */

    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm5, %xmm5           /* right = fl*right + (1-fl)*s2 */
    vmulsd  %xmm13, %xmm6, %xmm6
    vaddsd  %xmm11, %xmm6, %xmm6           /* left  */

    /* ---------- monotonicity check ---------- */
    /* if (right - s2)*(s2 - left) <= 0  ->  both = s2 */
    vsubsd  %xmm2, %xmm5, %xmm7            /* right - s2 */
    vsubsd  %xmm6, %xmm2, %xmm0            /* s2 - left */
    vmulsd  %xmm0, %xmm7, %xmm7
    vxorpd  %xmm0, %xmm0, %xmm0
    /* mask = (prod > 0) ? all-ones : 0 */
    vcmpltsd %xmm7, %xmm0, %xmm0           /* 0 < prod */
    vblendvpd %xmm0, %xmm5, %xmm2, %xmm5   /* select right or s2 */
    vblendvpd %xmm0, %xmm6, %xmm2, %xmm6

    /* ---------- store ---------- */
    vmovsd  %xmm6, (%rbx,%r9,8)            /* qm[7*i+v] = left  */
    vmovsd  %xmm5, (%r14,%r9,8)            /* qp[7*i+v] = right */

    inc     %r9
    cmp     $7, %r9
    jl      .Lvar

    /* ---------- floors ---------- */
    /* density = var 0, pressure = var 4 */
    vmovsd  0(%rbx), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rbx)
    vmovsd  0(%r14), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)

    vmovsd  32(%rbx), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rbx)
    vmovsd  32(%r14), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r14)

    /* ---------- advance ---------- */
    add     $56, %r12
    add     $8,  %r13
    add     $56, %rbx
    add     $56, %r14
    dec     %r15
    jnz     .Lcell

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.LC_one:
    .double 1.0
.LC_3:
    .double 3.0
.LC_4:
    .double 4.0
.LC_5:
    .double 5.0
.LC_7:
    .double 7.0
.LC_11:
    .double 11.0
.LC_13_12:
    .double 1.0833333333333333
.LC_quarter:
    .double 0.25
.LC_sixth:
    .double 0.16666666666666666
.LC_eps:
    .double 1e-36
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6

    .section .note.GNU-stack,"",@progbits
