/* spark_weno: fifth-order WENO-Z reconstruction
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 * rcx = qm, r8 = qp
 *
 * q holds n+4 cells (-2 .. n+1), 7 doubles each.
 * For cell i: s0..s4 are cells i-2..i+2, i.e. q + 56*i + 8*v + {0,56,...,224}.
 */

    .text
    .globl spark_weno
    .type  spark_weno, @function

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    vmovapd %xmm0, %xmm14           /* smalldens */
    vmovapd %xmm1, %xmm15           /* smallpres */

    mov     %rdi, %r12              /* n */
    mov     %rsi, %r13              /* q (cell -2) */
    mov     %rdx, %r14              /* flat */
    mov     %rcx, %rbx              /* qm */
    mov     %r8,  %r15              /* qp */

    xor     %r9, %r9                /* i = 0 */

.Lcell_loop:
    mov     %r9, %rax
    imul    $56, %rax, %rax
    lea     (%r13,%rax), %r10       /* -> s0 group of cell i */
    lea     (%rbx,%rax), %r11       /* qm + 7*i */
    lea     (%r15,%rax), %rsi       /* qp + 7*i */

    vmovsd  (%r14,%r9,8), %xmm13    /* f = flat[i] */

    xor     %rcx, %rcx              /* v */

.Lvar_loop:
    vmovsd     (%r10,%rcx,8), %xmm0         /* s0 */
    vmovsd   56(%r10,%rcx,8), %xmm1         /* s1 */
    vmovsd  112(%r10,%rcx,8), %xmm2         /* s2 */
    vmovsd  168(%r10,%rcx,8), %xmm3         /* s3 */
    vmovsd  224(%r10,%rcx,8), %xmm4         /* s4 */

    /* b1 */
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5             /* s0-2s1+s2 */
    vmulsd  .Lc4(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vfmadd231sd .Lc3(%rip), %xmm2, %xmm6    /* s0-4s1+3s2 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc13_12(%rip), %xmm5, %xmm5
    vfmadd231sd .Lc1_4(%rip), %xmm6, %xmm5
    vmovapd %xmm5, %xmm8                    /* b1 */

    /* b2 */
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5             /* s1-2s2+s3 */
    vsubsd  %xmm3, %xmm1, %xmm6             /* s1-s3 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc13_12(%rip), %xmm5, %xmm5
    vfmadd231sd .Lc1_4(%rip), %xmm6, %xmm5
    vmovapd %xmm5, %xmm9                    /* b2 */

    /* b3 */
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5             /* s2-2s3+s4 */
    vmulsd  .Lc3(%rip), %xmm2, %xmm6
    vfnmadd231sd .Lc4(%rip), %xmm3, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6             /* 3s2-4s3+s4 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lc13_12(%rip), %xmm5, %xmm5
    vfmadd231sd .Lc1_4(%rip), %xmm6, %xmm5
    vmovapd %xmm5, %xmm10                   /* b3 */

    /* tau = |b1-b3| */
    vsubsd  %xmm10, %xmm8, %xmm5
    vandpd  .Labs(%rip), %xmm5, %xmm5       /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    vmovsd  .Leps(%rip), %xmm7
    vmovsd  .Lone(%rip), %xmm6

    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8             /* c1 */

    vaddsd  %xmm7, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm5, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9             /* c2 */

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10           /* c3 */

    /* ---------------- right face ---------------- */
    vmulsd  .Lp1(%rip), %xmm8,  %xmm11      /* w1 = 0.1*c1 */
    vmulsd  .Lp6(%rip), %xmm9,  %xmm12      /* w2 = 0.6*c2 */
    vmulsd  .Lp3(%rip), %xmm10, %xmm6       /* w3 = 0.3*c3 */
    vaddsd  %xmm12, %xmm11, %xmm5
    vaddsd  %xmm6,  %xmm5,  %xmm5           /* sum */

    /* cand1 = (2 s0 - 7 s1 + 11 s2)/6 */
    vaddsd  %xmm0, %xmm0, %xmm7
    vfnmadd231sd .Lc7(%rip),  %xmm1, %xmm7
    vfmadd231sd  .Lc11(%rip), %xmm2, %xmm7
    vmulsd  .Lc1_6(%rip), %xmm7, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7            /* acc = w1*cand1 */

    /* cand2 = (-s1 + 5 s2 + 2 s3)/6 */
    vmulsd  .Lc5(%rip), %xmm2, %xmm11
    vsubsd  %xmm1, %xmm11, %xmm11
    vfmadd231sd .Lc2(%rip), %xmm3, %xmm11
    vmulsd  .Lc1_6(%rip), %xmm11, %xmm11
    vfmadd231sd %xmm12, %xmm11, %xmm7

    /* cand3 = (2 s2 + 5 s3 - s4)/6 */
    vaddsd  %xmm2, %xmm2, %xmm11
    vfmadd231sd .Lc5(%rip), %xmm3, %xmm11
    vsubsd  %xmm4, %xmm11, %xmm11
    vmulsd  .Lc1_6(%rip), %xmm11, %xmm11
    vfmadd231sd %xmm6, %xmm11, %xmm7

    vdivsd  %xmm5, %xmm7, %xmm7             /* right raw */

    /* flattening */
    vmovsd  .Lone(%rip), %xmm5
    vsubsd  %xmm13, %xmm5, %xmm5            /* 1-f */
    vmulsd  %xmm13, %xmm7, %xmm7
    vfmadd231sd %xmm5, %xmm2, %xmm7         /* right */

    /* ---------------- left face ---------------- */
    vmulsd  .Lp3(%rip), %xmm8,  %xmm11      /* w1 = 0.3*c1 */
    vmulsd  .Lp6(%rip), %xmm9,  %xmm12      /* w2 = 0.6*c2 */
    vmulsd  .Lp1(%rip), %xmm10, %xmm6       /* w3 = 0.1*c3 */
    vaddsd  %xmm12, %xmm11, %xmm5
    vaddsd  %xmm6,  %xmm5,  %xmm5           /* sum */

    /* cand1 = (-s0 + 5 s1 + 2 s2)/6 */
    vmulsd  .Lc5(%rip), %xmm1, %xmm8
    vsubsd  %xmm0, %xmm8, %xmm8
    vfmadd231sd .Lc2(%rip), %xmm2, %xmm8
    vmulsd  .Lc1_6(%rip), %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8            /* acc */

    /* cand2 = (2 s1 + 5 s2 - s3)/6 */
    vaddsd  %xmm1, %xmm1, %xmm9
    vfmadd231sd .Lc5(%rip), %xmm2, %xmm9
    vsubsd  %xmm3, %xmm9, %xmm9
    vmulsd  .Lc1_6(%rip), %xmm9, %xmm9
    vfmadd231sd %xmm12, %xmm9, %xmm8

    /* cand3 = (11 s2 - 7 s3 + 2 s4)/6 */
    vmulsd  .Lc11(%rip), %xmm2, %xmm10
    vfnmadd231sd .Lc7(%rip), %xmm3, %xmm10
    vfmadd231sd  .Lc2(%rip), %xmm4, %xmm10
    vmulsd  .Lc1_6(%rip), %xmm10, %xmm10
    vfmadd231sd %xmm6, %xmm10, %xmm8

    vdivsd  %xmm5, %xmm8, %xmm8             /* left raw */

    vmovsd  .Lone(%rip), %xmm5
    vsubsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm8, %xmm8
    vfmadd231sd %xmm5, %xmm2, %xmm8         /* left */

    /* (right - s2)*(s2 - left) <= 0  ->  both = s2 */
    vsubsd  %xmm2, %xmm7, %xmm5
    vsubsd  %xmm8, %xmm2, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vcmpnltsd %xmm5, %xmm6, %xmm5           /* !(0 < prod) : true if prod<=0 or NaN */
    vblendvpd %xmm5, %xmm2, %xmm7, %xmm7
    vblendvpd %xmm5, %xmm2, %xmm8, %xmm8

    vmovsd  %xmm8, (%r11,%rcx,8)            /* qm = left */
    vmovsd  %xmm7, (%rsi,%rcx,8)            /* qp = right */

    inc     %rcx
    cmp     $7, %rcx
    jl      .Lvar_loop

    /* floors */
    vmovsd  (%r11), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    vmovsd  (%rsi), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    vmovsd  32(%r11), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r11)
    vmovsd  32(%rsi), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsi)

    inc     %r9
    cmp     %r12, %r9
    jl      .Lcell_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Labs:      .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
    .align 8
.Lone:      .double 1.0
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc13_12:   .double 1.0833333333333333333333333
.Lc1_4:     .double 0.25
.Lc1_6:     .double 0.1666666666666666666666667
.Lp1:       .double 0.1
.Lp3:       .double 0.3
.Lp6:       .double 0.6
.Leps:      .double 1e-36

    .section .note.GNU-stack,"",@progbits
