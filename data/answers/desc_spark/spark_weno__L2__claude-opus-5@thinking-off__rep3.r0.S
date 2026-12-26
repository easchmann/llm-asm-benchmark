/* spark_weno.S --- WENO-Z reconstruction (x86-64, System V, AVX)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 *   rdi  = n
 *   rsi  = q     (7 doubles per cell, cells -2 .. n+1)
 *   rdx  = flat  (n elements)
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx  = qm    (7*n doubles)
 *   r8   = qp    (7*n doubles)
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .align  16
spark_weno:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        sub     $64, %rsp               /* scratch area */

        test    %rdi, %rdi
        jle     .Lepilogue

        vmovsd  %xmm0, 0(%rsp)          /* smalldens */
        vmovsd  %xmm1, 8(%rsp)          /* smallpres */

        mov     %rdi, %r12              /* n            */
        mov     %rsi, %r13              /* row pointer: &q[7*i] (cell i-2) */
        mov     %rdx, %r9               /* flat         */
        xor     %r10, %r10              /* i = 0        */

.Lcell_loop:
        vmovsd  (%r9,%r10,8), %xmm14            /* f     */
        vmovsd  .LCone(%rip), %xmm15
        vsubsd  %xmm14, %xmm15, %xmm15          /* 1 - f */
        vmovsd  %xmm14, 16(%rsp)
        vmovsd  %xmm15, 24(%rsp)

        xor     %rbx, %rbx                      /* v = 0 */

.Lvar_loop:
        lea     (%r13,%rbx,8), %r11             /* &q_{i-2}[v] */

        vmovsd    0(%r11), %xmm0                /* a = q_{i-2} */
        vmovsd   56(%r11), %xmm1                /* b = q_{i-1} */
        vmovsd  112(%r11), %xmm2                /* c = q_{i}   */
        vmovsd  168(%r11), %xmm3                /* d = q_{i+1} */
        vmovsd  224(%r11), %xmm4                /* e = q_{i+2} */

/* ---------------- smoothness indicators ---------------- */
        /* beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2 */
        vaddsd  %xmm1, %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC13_12(%rip), %xmm5, %xmm5

        vmulsd  .LC4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LC3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LCquarter(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5              /* beta1 */

        /* beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2 */
        vaddsd  %xmm2, %xmm2, %xmm6
        vsubsd  %xmm6, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC13_12(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LCquarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6              /* beta2 */

        /* beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2 */
        vaddsd  %xmm3, %xmm3, %xmm7
        vsubsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC13_12(%rip), %xmm7, %xmm7

        vmulsd  .LC3(%rip), %xmm2, %xmm8
        vmulsd  .LC4(%rip), %xmm3, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LCquarter(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7              /* beta3 */

        /* tau5 = |beta1 - beta3| */
        vsubsd  %xmm7, %xmm5, %xmm8
        vandpd  .LCabs(%rip), %xmm8, %xmm8       /* tau5 */

        /* t_k = 1 + tau5/(beta_k + eps) */
        vmovsd  .LCeps(%rip), %xmm9
        vaddsd  %xmm9, %xmm5, %xmm5
        vaddsd  %xmm9, %xmm6, %xmm6
        vaddsd  %xmm9, %xmm7, %xmm7
        vdivsd  %xmm5, %xmm8, %xmm5
        vdivsd  %xmm6, %xmm8, %xmm6
        vdivsd  %xmm7, %xmm8, %xmm7
        vmovsd  .LCone(%rip), %xmm9
        vaddsd  %xmm9, %xmm5, %xmm5              /* t1 */
        vaddsd  %xmm9, %xmm6, %xmm6              /* t2 */
        vaddsd  %xmm9, %xmm7, %xmm7              /* t3 */

/* ---------------- plus side (right face) ---------------- */
        vmulsd  .LC0_1(%rip), %xmm5, %xmm8       /* alpha1 */
        vmulsd  .LC0_6(%rip), %xmm6, %xmm9       /* alpha2 */
        vmulsd  .LC0_3(%rip), %xmm7, %xmm10      /* alpha3 */
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm8             /* w1+ */
        vdivsd  %xmm11, %xmm9, %xmm9             /* w2+ */
        vdivsd  %xmm11, %xmm10, %xmm10           /* w3+ */

        /* P1 = 1/3 a - 7/6 b + 11/6 c */
        vmulsd  .LC1_3(%rip), %xmm0, %xmm11
        vmulsd  .LC7_6(%rip), %xmm1, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC11_6(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm8, %xmm11, %xmm13

        /* P2 = -1/6 b + 5/6 c + 1/3 d */
        vmulsd  .LC5_6(%rip), %xmm2, %xmm11
        vmulsd  .LC1_6(%rip), %xmm1, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC1_3(%rip), %xmm3, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13

        /* P3 = 1/3 c + 5/6 d - 1/6 e */
        vmulsd  .LC1_3(%rip), %xmm2, %xmm11
        vmulsd  .LC5_6(%rip), %xmm3, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC1_6(%rip), %xmm4, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm10, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13           /* sum w+_k P_k */

        /* u+ = f*recon + (1-f)*c */
        vmulsd  16(%rsp), %xmm13, %xmm13
        vmulsd  24(%rsp), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm13, %xmm13           /* u+ */

/* ---------------- minus side (left face) ---------------- */
        vmulsd  .LC0_3(%rip), %xmm5, %xmm8
        vmulsd  .LC0_6(%rip), %xmm6, %xmm9
        vmulsd  .LC0_1(%rip), %xmm7, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm8             /* w1- */
        vdivsd  %xmm11, %xmm9, %xmm9             /* w2- */
        vdivsd  %xmm11, %xmm10, %xmm10           /* w3- */

        /* M1 = -1/6 a + 5/6 b + 1/3 c */
        vmulsd  .LC5_6(%rip), %xmm1, %xmm11
        vmulsd  .LC1_6(%rip), %xmm0, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC1_3(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm8, %xmm11, %xmm14

        /* M2 = 1/3 b + 5/6 c - 1/6 d */
        vmulsd  .LC1_3(%rip), %xmm1, %xmm11
        vmulsd  .LC5_6(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC1_6(%rip), %xmm3, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm14, %xmm14

        /* M3 = 11/6 c - 7/6 d + 1/3 e */
        vmulsd  .LC11_6(%rip), %xmm2, %xmm11
        vmulsd  .LC7_6(%rip), %xmm3, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC1_3(%rip), %xmm4, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm10, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm14, %xmm14           /* sum w-_k M_k */

        /* u- = f*recon + (1-f)*c */
        vmulsd  16(%rsp), %xmm14, %xmm14
        vmulsd  24(%rsp), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm14, %xmm14           /* u- */

/* ---------------- monotonicity reset ---------------- */
        /* if ((u+ - c)*(c - u-) <= 0)  u+ = u- = c  */
        vsubsd  %xmm2, %xmm13, %xmm11            /* u+ - c */
        vsubsd  %xmm14, %xmm2, %xmm12            /* c - u- */
        vmulsd  %xmm12, %xmm11, %xmm11           /* product */
        vxorpd  %xmm12, %xmm12, %xmm12
        vcmpltsd %xmm11, %xmm12, %xmm12          /* mask = (0 < product) */
        vblendvpd %xmm12, %xmm13, %xmm2, %xmm13  /* keep u+ else c */
        vblendvpd %xmm12, %xmm14, %xmm2, %xmm14  /* keep u- else c */

/* ---------------- floors: rho (v=0), p (v=4) ---------------- */
        test    %rbx, %rbx
        je      .Lfloor_dens
        cmp     $4, %rbx
        je      .Lfloor_pres
        jmp     .Lstore

.Lfloor_dens:
        vmovsd  0(%rsp), %xmm11
        vmaxsd  %xmm11, %xmm13, %xmm13
        vmaxsd  %xmm11, %xmm14, %xmm14
        jmp     .Lstore

.Lfloor_pres:
        vmovsd  8(%rsp), %xmm11
        vmaxsd  %xmm11, %xmm13, %xmm13
        vmaxsd  %xmm11, %xmm14, %xmm14

.Lstore:
        vmovsd  %xmm13, (%r8,%rbx,8)             /* qp[7*i+v] */
        vmovsd  %xmm14, (%rcx,%rbx,8)            /* qm[7*i+v] */

        inc     %rbx
        cmp     $7, %rbx
        jl      .Lvar_loop

        add     $56, %r13                        /* next cell row in q */
        add     $56, %rcx
        add     $56, %r8
        inc     %r10
        cmp     %r12, %r10
        jl      .Lcell_loop

.Lepilogue:
        add     $64, %rsp
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   spark_weno, .-spark_weno

/* ---------------- constants ---------------- */
        .section .rodata
        .align  16
.LCabs:         .quad   0x7fffffffffffffff
                .quad   0x7fffffffffffffff
        .align  8
.LCone:         .double 1.0
.LC3:           .double 3.0
.LC4:           .double 4.0
.LCquarter:     .double 0.25
.LC13_12:       .double 1.0833333333333333333333333333333333
.LCeps:         .double 1.0e-36
.LC0_1:         .double 0.1
.LC0_3:         .double 0.3
.LC0_6:         .double 0.6
.LC1_3:         .double 0.33333333333333333333333333333333333
.LC1_6:         .double 0.16666666666666666666666666666666667
.LC5_6:         .double 0.83333333333333333333333333333333333
.LC7_6:         .double 1.1666666666666666666666666666666667
.LC11_6:        .double 1.8333333333333333333333333333333333

        .section .note.GNU-stack,"",@progbits
