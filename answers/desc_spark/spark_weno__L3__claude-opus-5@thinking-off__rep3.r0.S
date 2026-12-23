/* spark_weno: fifth-order WENO-Z reconstruction, x86-64 SysV, AVX
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *  rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *  rcx = qm, r8 = qp
 *
 * q layout: value v of cell i is q[7*(i+2)+v], so cell (i-2) var v is
 * at q + 8*(7*i + v); the stencil s0..s4 is at offsets 0,56,112,168,224.
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function
    .align  16

spark_weno:
    test    %rdi, %rdi
    jle     .Lret

    push    %rbx
    push    %r12
    push    %r13

    vmovsd  %xmm0, %xmm0, %xmm14          /* smalldens */
    vmovsd  %xmm1, %xmm1, %xmm15          /* smallpres */

    xor     %r9, %r9                      /* i = 0 */
    mov     %rsi, %r10                    /* r10 = &q[7*i] = cell i-2 var 0 */
    mov     %rcx, %r11                    /* r11 = &qm[7*i] */
    mov     %r8,  %rbx                    /* rbx = &qp[7*i] */

.Lcell:
    vmovsd  (%rdx,%r9,8), %xmm13          /* f = flat[i] */
    vmovsd  .LCone(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12        /* 1 - f */

    xor     %r12, %r12                    /* v = 0 */

.Lvar:
    lea     (%r10,%r12,8), %r13           /* &s0 */
    vmovsd      (%r13), %xmm0             /* s0 */
    vmovsd    56(%r13), %xmm1             /* s1 */
    vmovsd   112(%r13), %xmm2             /* s2 */
    vmovsd   168(%r13), %xmm3             /* s3 */
    vmovsd   224(%r13), %xmm4             /* s4 */

/* ---------------- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ------- */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5           /* s0-2s1+s2 */
    vmulsd  %xmm5, %xmm5, %xmm5

    vmulsd  .LCfour(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmulsd  .LCthree(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6           /* s0-4s1+3s2 */
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .LC1312(%rip), %xmm5, %xmm5
    vmulsd  .LCqrt(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8            /* b1 */

/* ---------------- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ------------ */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5

    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .LC1312(%rip), %xmm5, %xmm5
    vmulsd  .LCqrt(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9            /* b2 */

/* ---------------- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ------- */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5

    vmulsd  .LCthree(%rip), %xmm2, %xmm6
    vmulsd  .LCfour(%rip),  %xmm3, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6            /* 3s2-4s3+s4 */
    vmulsd  %xmm6, %xmm6, %xmm6

    vmulsd  .LC1312(%rip), %xmm5, %xmm5
    vmulsd  .LCqrt(%rip),  %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10           /* b3 */

/* ---------------- tau = |b1-b3| ; c_k = 1 + tau/(b_k+1e-36) ----------- */
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .LCabs(%rip), %xmm11, %xmm11   /* tau */

    vmovsd  .LCeps(%rip), %xmm7
    vaddsd  %xmm7, %xmm8,  %xmm8
    vaddsd  %xmm7, %xmm9,  %xmm9
    vaddsd  %xmm7, %xmm10, %xmm10

    vmovsd  .LCone(%rip), %xmm6
    vdivsd  %xmm8,  %xmm11, %xmm8
    vaddsd  %xmm6,  %xmm8,  %xmm8          /* c1 */
    vdivsd  %xmm9,  %xmm11, %xmm9
    vaddsd  %xmm6,  %xmm9,  %xmm9          /* c2 */
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm6,  %xmm10, %xmm10         /* c3 */

/* ---------------- right face ------------------------------------------
 * p1 = (2 s0 - 7 s1 + 11 s2)/6
 * p2 = ( -s1 + 5 s2 + 2 s3)/6
 * p3 = ( 2 s2 + 5 s3 -   s4)/6
 * weights 0.1*c1, 0.6*c2, 0.3*c3
 */
    vaddsd  %xmm0, %xmm0, %xmm5            /* 2 s0 */
    vmulsd  .LCseven(%rip),  %xmm1, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LCeleven(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LCsixth(%rip),  %xmm5, %xmm5  /* p1 */

    vmulsd  .LCfive(%rip), %xmm2, %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  .LCsixth(%rip), %xmm6, %xmm6   /* p2 */

    vmulsd  .LCfive(%rip), %xmm3, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7
    vsubsd  %xmm4, %xmm7, %xmm7
    vmulsd  .LCsixth(%rip), %xmm7, %xmm7   /* p3 */

    vmulsd  .LCw01(%rip), %xmm8,  %xmm1    /* a1 = 0.1 c1 */
    vmulsd  .LCw06(%rip), %xmm9,  %xmm0    /* a2 = 0.6 c2 */
    vmulsd  .LCw03(%rip), %xmm10, %xmm3    /* a3 = 0.3 c3 */

    vmulsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5            /* numerator */
    vaddsd  %xmm0, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6            /* sum of weights */
    vdivsd  %xmm6, %xmm5, %xmm5            /* right face raw */

/* flattening: face = f*face + (1-f)*s2 */
    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5            /* xmm5 = right (qp) */

/* ---------------- left face -------------------------------------------
 * p1 = ( -s0 + 5 s1 + 2 s2)/6
 * p2 = ( 2 s1 + 5 s2 -   s3)/6
 * p3 = (11 s2 - 7 s3 + 2 s4)/6
 * weights 0.3*c1, 0.6*c2, 0.1*c3
 */
    vmovsd      (%r13), %xmm0              /* s0 */
    vmovsd    56(%r13), %xmm1              /* s1 */
    vmovsd   168(%r13), %xmm3              /* s3 */

    vmulsd  .LCfive(%rip), %xmm1, %xmm6
    vsubsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmulsd  .LCsixth(%rip), %xmm6, %xmm6   /* p1l */

    vmulsd  .LCfive(%rip), %xmm2, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vmulsd  .LCsixth(%rip), %xmm7, %xmm7   /* p2l */

    vmulsd  .LCeleven(%rip), %xmm2, %xmm0
    vmulsd  .LCseven(%rip),  %xmm3, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .LCsixth(%rip), %xmm0, %xmm0   /* p3l */

    vmulsd  .LCw03(%rip), %xmm8,  %xmm1    /* a1 = 0.3 c1 */
    vmulsd  .LCw06(%rip), %xmm9,  %xmm3    /* a2 = 0.6 c2 */
    vmulsd  .LCw01(%rip), %xmm10, %xmm4    /* a3 = 0.1 c3 */

    vmulsd  %xmm1, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6            /* numerator */
    vaddsd  %xmm3, %xmm1, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7            /* sum */
    vdivsd  %xmm7, %xmm6, %xmm6            /* left face raw */

    vmulsd  %xmm13, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6            /* xmm6 = left (qm) */

/* ---------------- monotonicity check --------------------------------- */
    vsubsd  %xmm2, %xmm5, %xmm0            /* right - s2 */
    vsubsd  %xmm6, %xmm2, %xmm1            /* s2 - left  */
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    /* if !(prod > 0) -> both faces = s2 ; NaN also falls back to s2 */
    vcmpnltsd %xmm0, %xmm1, %xmm7          /* mask = (0 < prod) ? all1 : 0 */
    vblendvpd %xmm7, %xmm5, %xmm2, %xmm5
    vblendvpd %xmm7, %xmm6, %xmm2, %xmm6

/* ---------------- store ---------------------------------------------- */
    vmovsd  %xmm6, (%r11,%r12,8)           /* qm[7*i+v] */
    vmovsd  %xmm5, (%rbx,%r12,8)           /* qp[7*i+v] */

    inc     %r12
    cmp     $7, %r12
    jb      .Lvar

/* ---------------- floors on density (v=0) and pressure (v=4) --------- */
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

/* ---------------- next cell ----------------------------------------- */
    add     $56, %r10
    add     $56, %r11
    add     $56, %rbx
    inc     %r9
    cmp     %rdi, %r9
    jb      .Lcell

    pop     %r13
    pop     %r12
    pop     %rbx
.Lret:
    vzeroupper
    ret

    .size   spark_weno, .-spark_weno

/* ------------------------- constants ------------------------------- */
    .section .rodata
    .align  16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .align  8
.LCone:     .double 1.0
.LCqrt:     .double 0.25
.LC1312:    .double 1.0833333333333333333333333333333333
.LCthree:   .double 3.0
.LCfour:    .double 4.0
.LCfive:    .double 5.0
.LCseven:   .double 7.0
.LCeleven:  .double 11.0
.LCsixth:   .double 0.16666666666666666666666666666666667
.LCeps:     .double 1.0e-36
.LCw01:     .double 0.1
.LCw06:     .double 0.6
.LCw03:     .double 0.3
