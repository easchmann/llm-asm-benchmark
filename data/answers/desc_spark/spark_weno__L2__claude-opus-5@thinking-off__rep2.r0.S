/* call-id: 081677 */
/* WENO-Z reconstruction, x86-64 SysV, scalar SSE2 implementation */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

/*
 * void spark_weno(long n,                  %rdi
 *                 const double *q,         %rsi
 *                 const double *flat,      %rdx
 *                 double smalldens,        %xmm0
 *                 double smallpres,        %xmm1
 *                 double *qm,              %rcx
 *                 double *qp)              %r8
 *
 * q[7*(i+2)+v] for i in [-2, n+1]
 * qm[7*i+v], qp[7*i+v] for i in [0, n)
 */

spark_weno:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        test    %rdi, %rdi
        jle     .Ldone

        /* stash scalars */
        vmovsd  %xmm0, -56(%rbp)        /* smalldens */
        vmovsd  %xmm1, -64(%rbp)        /* smallpres */

        mov     %rdi, %r15              /* n */
        mov     %rsi, %r12              /* q base (cell -2) */
        mov     %rdx, %r13              /* flat */
        mov     %rcx, %r14              /* qm */
        mov     %r8,  %rbx              /* qp */

        xor     %r9, %r9                /* i = 0 */

.Lcell_loop:
        /* base pointer for cell i's variable 0 = &q[7*(i+2)]  */
        /* q_{i-2} is at offset 0 from &q[7*i] ... use rax = q + 56*i */
        mov     %r9, %rax
        imul    $56, %rax, %rax
        lea     (%r12,%rax), %r10       /* r10 = &q[7*i] == &q_{i-2} var0 */

        /* flat_i */
        vmovsd  (%r13,%r9,8), %xmm15    /* f */

        /* output pointers */
        mov     %r9, %rax
        imul    $56, %rax, %rax
        lea     (%r14,%rax), %r11       /* &qm[7*i] */
        lea     (%rbx,%rax), %rcx       /* &qp[7*i] */

        xor     %rsi, %rsi              /* v = 0 */

.Lvar_loop:
        /* load the five stencil values */
        vmovsd  0(%r10,%rsi,8), %xmm0   /* a = q_{i-2} */
        vmovsd  56(%r10,%rsi,8), %xmm1  /* b = q_{i-1} */
        vmovsd  112(%r10,%rsi,8), %xmm2 /* c = q_i     */
        vmovsd  168(%r10,%rsi,8), %xmm3 /* d = q_{i+1} */
        vmovsd  224(%r10,%rsi,8), %xmm4 /* e = q_{i+2} */

        /* ---- smoothness indicators ---- */
        /* t1 = a - 2b + c */
        vaddsd  %xmm1, %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5     /* t1 */
        /* t2 = a - 4b + 3c */
        vmulsd  .LC4(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LC3(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6     /* t2 */
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC14(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8     /* beta1 */

        /* t1 = b - 2c + d */
        vaddsd  %xmm2, %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        /* t2 = b - d */
        vsubsd  %xmm3, %xmm1, %xmm6
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC14(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9     /* beta2 */

        /* t1 = c - 2d + e */
        vaddsd  %xmm3, %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        /* t2 = 3c - 4d + e */
        vmulsd  .LC3(%rip), %xmm2, %xmm6
        vmulsd  .LC4(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC14(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10    /* beta3 */

        /* tau5 = |beta1 - beta3| */
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  .LCabs(%rip), %xmm11, %xmm11    /* tau5 */

        /* r_k = 1 + tau5/(beta_k + eps) */
        vmovsd  .LCeps(%rip), %xmm5
        vmovsd  .LCone(%rip), %xmm6

        vaddsd  %xmm5, %xmm8, %xmm8
        vdivsd  %xmm8, %xmm11, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8     /* r1 */

        vaddsd  %xmm5, %xmm9, %xmm9
        vdivsd  %xmm9, %xmm11, %xmm9
        vaddsd  %xmm6, %xmm9, %xmm9     /* r2 */

        vaddsd  %xmm5, %xmm10, %xmm10
        vdivsd  %xmm10, %xmm11, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10   /* r3 */

        /* ---------------- plus side (right face) ---------------- */
        /* alphas: 0.1*r1, 0.6*r2, 0.3*r3 */
        vmulsd  .LCp1(%rip), %xmm8, %xmm5       /* a1 */
        vmulsd  .LCp6(%rip), %xmm9, %xmm6       /* a2 */
        vmulsd  .LCp3(%rip), %xmm10, %xmm7      /* a3 */
        vaddsd  %xmm6, %xmm5, %xmm12
        vaddsd  %xmm7, %xmm12, %xmm12           /* sum */

        /* P1 = (1/3)a - (7/6)b + (11/6)c */
        vmulsd  .LC1o3(%rip), %xmm0, %xmm13
        vmulsd  .LC7o6(%rip), %xmm1, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  .LC11o6(%rip), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13          /* P1 */
        vmulsd  %xmm5, %xmm13, %xmm13           /* a1*P1 */

        /* P2 = -(1/6)b + (5/6)c + (1/3)d */
        vmulsd  .LC5o6(%rip), %xmm2, %xmm14
        vmulsd  .LC1o6(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm14, %xmm14
        vmulsd  .LC1o3(%rip), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14           /* P2 */
        vmulsd  %xmm6, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13

        /* P3 = (1/3)c + (5/6)d - (1/6)e */
        vmulsd  .LC1o3(%rip), %xmm2, %xmm14
        vmulsd  .LC5o6(%rip), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        vmulsd  .LC1o6(%rip), %xmm4, %xmm5
        vsubsd  %xmm5, %xmm14, %xmm14           /* P3 */
        vmulsd  %xmm7, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13

        vdivsd  %xmm12, %xmm13, %xmm13          /* sum omega+_k P_k */

        /* u+ = f*recon + (1-f)*c */
        vmovsd  .LCone(%rip), %xmm5
        vsubsd  %xmm15, %xmm5, %xmm5            /* 1-f */
        vmulsd  %xmm15, %xmm13, %xmm13
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm13, %xmm13           /* u+  (xmm13) */

        /* ---------------- minus side (left face) ---------------- */
        /* alphas: 0.3*r1, 0.6*r2, 0.1*r3 */
        vmulsd  .LCp3(%rip), %xmm8, %xmm5       /* b1 */
        vmulsd  .LCp6(%rip), %xmm9, %xmm6       /* b2 */
        vmulsd  .LCp1(%rip), %xmm10, %xmm7      /* b3 */
        vaddsd  %xmm6, %xmm5, %xmm12
        vaddsd  %xmm7, %xmm12, %xmm12           /* sum */

        /* M1 = -(1/6)a + (5/6)b + (1/3)c */
        vmulsd  .LC5o6(%rip), %xmm1, %xmm11
        vmulsd  .LC1o6(%rip), %xmm0, %xmm14
        vsubsd  %xmm14, %xmm11, %xmm11
        vmulsd  .LC1o3(%rip), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm11, %xmm11          /* M1 */
        vmulsd  %xmm5, %xmm11, %xmm11

        /* M2 = (1/3)b + (5/6)c - (1/6)d */
        vmulsd  .LC1o3(%rip), %xmm1, %xmm14
        vmulsd  .LC5o6(%rip), %xmm2, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        vmulsd  .LC1o6(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm14, %xmm14           /* M2 */
        vmulsd  %xmm6, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm11, %xmm11

        /* M3 = (11/6)c - (7/6)d + (1/3)e */
        vmulsd  .LC11o6(%rip), %xmm2, %xmm14
        vmulsd  .LC7o6(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm14, %xmm14
        vmulsd  .LC1o3(%rip), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14           /* M3 */
        vmulsd  %xmm7, %xmm14, %xmm14
        vaddsd  %xmm14, %xmm11, %xmm11

        vdivsd  %xmm12, %xmm11, %xmm11          /* sum omega-_k M_k */

        vmovsd  .LCone(%rip), %xmm5
        vsubsd  %xmm15, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm11, %xmm11
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm11, %xmm11           /* u-  (xmm11) */

        /* monotonicity check: (u+ - c)*(c - u-) <= 0  ->  both = c */
        vsubsd  %xmm2, %xmm13, %xmm5            /* u+ - c */
        vsubsd  %xmm11, %xmm2, %xmm6            /* c - u- */
        vmulsd  %xmm6, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        /* mask = (prod > 0) ? all-ones : 0 ; cmp ordered greater-than */
        vcmpnlesd %xmm6, %xmm5, %xmm7           /* xmm7 = (prod > 0) */
        vblendvpd %xmm7, %xmm13, %xmm2, %xmm13
        vblendvpd %xmm7, %xmm11, %xmm2, %xmm11

        /* store */
        vmovsd  %xmm11, (%r11,%rsi,8)           /* qm */
        vmovsd  %xmm13, (%rcx,%rsi,8)           /* qp */

        inc     %rsi
        cmp     $7, %rsi
        jl      .Lvar_loop

        /* floors: rho = var 0, p = var 4 */
        vmovsd  -56(%rbp), %xmm0        /* smalldens */
        vmovsd  -64(%rbp), %xmm1        /* smallpres */

        vmovsd  0(%r11), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 0(%r11)
        vmovsd  0(%rcx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, 0(%rcx)

        vmovsd  32(%r11), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r11)
        vmovsd  32(%rcx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%rcx)

        inc     %r9
        cmp     %r15, %r9
        jl      .Lcell_loop

.Ldone:
        vzeroupper
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LCone:
        .double 1.0
.LCeps:
        .double 1e-36
.LC3:
        .double 3.0
.LC4:
        .double 4.0
.LC1312:
        .double 1.0833333333333333333333333333333333
.LC14:
        .double 0.25
.LCp1:
        .double 0.1
.LCp3:
        .double 0.3
.LCp6:
        .double 0.6
.LC1o3:
        .double 0.33333333333333333333333333333333
.LC1o6:
        .double 0.16666666666666666666666666666667
.LC5o6:
        .double 0.83333333333333333333333333333333
.LC7o6:
        .double 1.1666666666666666666666666666667
.LC11o6:
        .double 1.8333333333333333333333333333333

        .section .note.GNU-stack,"",@progbits
