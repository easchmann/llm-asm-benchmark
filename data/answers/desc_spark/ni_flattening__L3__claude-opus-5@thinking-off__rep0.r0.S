        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell i, value v  ->  q[7*(i+2)+v], i.e. byte offset 56*i + 112 + 8*v.
 * Indices: 0 rho, 1 u(x-vel), 2 v, 3 w, 4 p, 5 gamma, 6 e.
 *
 * For each cell i in [0,n):
 *   d     = |p[i+1] - p[i-1]|
 *   denom = max(|p[i+2] - p[i-2]|, 1e-99)
 *   b     = d / denom
 *   z     = d / (gamma[i] * p[i])
 *   if (u[i+1] < u[i]):
 *       t1 = clamp((0.85 - b)/0.10, 0, 1)
 *       t2 = min((0.75 - z)/0.50, 1)
 *       flat[i] = min(max(t1, t2), 1)
 *   else:
 *       flat[i] = 1
 */

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* rax -> p[i-2] for i = 0  (q + 8*4 = pressure slot of cell -2)
           rcx -> u[i-2] for i = 0  (q + 8*1 = x-velocity slot of cell -2) */
        leaq    32(%rsi), %rax
        leaq    8(%rsi),  %rcx

        vmovsd  .Lc_tiny(%rip),    %xmm8   /* 1e-99 */
        vmovsd  .Lc_085(%rip),     %xmm9   /* 0.85  */
        vmovsd  .Lc_010(%rip),     %xmm10  /* 0.10  */
        vmovsd  .Lc_075(%rip),     %xmm11  /* 0.75  */
        vmovsd  .Lc_050(%rip),     %xmm12  /* 0.50  */
        vmovsd  .Lc_one(%rip),     %xmm13  /* 1.0   */
        vxorpd  %xmm14, %xmm14, %xmm14     /* 0.0   */
        vmovsd  .Lc_absmask(%rip), %xmm15  /* 0x7fffffffffffffff */

        xorl    %r8d, %r8d                 /* i = 0 */

.Lloop:
        /* ---- shock test: u[i+1] < u[i] ? ----
           u[i]   is 2 cells past u[i-2] -> +112
           u[i+1] is 3 cells past u[i-2] -> +168 */
        vmovsd  112(%rcx), %xmm0           /* u[i]   */
        vmovsd  168(%rcx), %xmm1           /* u[i+1] */
        vcomisd %xmm1, %xmm0               /* flags from u[i] ? u[i+1] */
        jbe     .Lflatone                  /* not (u[i+1] < u[i]) -> 1.0 */

        /* ---- d = |p[i+1] - p[i-1]| ---- */
        vmovsd  168(%rax), %xmm0           /* p[i+1] */
        vsubsd  56(%rax),  %xmm0, %xmm0    /* - p[i-1] */
        vandpd  %xmm15, %xmm0, %xmm0       /* d */

        /* ---- denom = max(|p[i+2] - p[i-2]|, 1e-99) ---- */
        vmovsd  224(%rax), %xmm1           /* p[i+2] */
        vsubsd  (%rax),    %xmm1, %xmm1    /* - p[i-2] */
        vandpd  %xmm15, %xmm1, %xmm1
        vmaxsd  %xmm8,  %xmm1, %xmm1       /* denom */

        /* ---- b = d / denom ---- */
        vdivsd  %xmm1, %xmm0, %xmm2        /* b */

        /* ---- z = d / (gamma[i] * p[i]) ---- */
        vmovsd  112(%rax), %xmm3           /* p[i]     */
        vmulsd  120(%rax), %xmm3, %xmm3    /* * gamma[i] */
        vdivsd  %xmm3, %xmm0, %xmm3        /* z */

        /* ---- t1 = clamp((0.85 - b)/0.10, 0, 1) ---- */
        vsubsd  %xmm2, %xmm9, %xmm2
        vdivsd  %xmm10, %xmm2, %xmm2
        vmaxsd  %xmm14, %xmm2, %xmm2
        vminsd  %xmm13, %xmm2, %xmm2

        /* ---- t2 = min((0.75 - z)/0.50, 1) ---- */
        vsubsd  %xmm3, %xmm11, %xmm3
        vdivsd  %xmm12, %xmm3, %xmm3
        vminsd  %xmm13, %xmm3, %xmm3

        /* ---- flat = min(max(t1,t2), 1) ---- */
        vmaxsd  %xmm3,  %xmm2, %xmm2
        vminsd  %xmm13, %xmm2, %xmm2

        vmovsd  %xmm2, (%rdx)
        jmp     .Ladvance

.Lflatone:
        vmovsd  %xmm13, (%rdx)

.Ladvance:
        addq    $56, %rax
        addq    $56, %rcx
        addq    $8,  %rdx
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  8
.Lc_tiny:
        .quad   0x2B2BFF2EE48E0530      /* 1e-99 */
.Lc_085:
        .double 0.85
.Lc_010:
        .double 0.10
.Lc_075:
        .double 0.75
.Lc_050:
        .double 0.50
.Lc_one:
        .double 1.0
.Lc_absmask:
        .quad   0x7FFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
