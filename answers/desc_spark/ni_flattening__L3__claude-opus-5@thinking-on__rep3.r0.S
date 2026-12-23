/* ni_flattening: x86-64 (SysV), AT&T syntax, SSE2/AVX
 *
 *  void ni_flattening(long n, const double *q, double *flat)
 *      rdi = n, rsi = q, rdx = flat
 *
 *  q layout: 7 doubles per cell, cells -2 .. n+1
 *            value v of cell i at q[7*(i+2)+v]
 *            v: 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eint
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* preload constants */
        vmovsd  .Labsmask(%rip), %xmm8          /* 0x7fffffffffffffff */
        vmovsd  .Ltiny(%rip),    %xmm9          /* 1e-99              */
        vmovsd  .Lc085(%rip),    %xmm10         /* 0.85               */
        vmovsd  .Lc010(%rip),    %xmm11         /* 0.10               */
        vmovsd  .Lc075(%rip),    %xmm12         /* 0.75               */
        vmovsd  .Lc050(%rip),    %xmm13         /* 0.50               */
        vmovsd  .Lone(%rip),     %xmm14         /* 1.0                */
        vxorpd  %xmm15, %xmm15, %xmm15          /* 0.0                */

        /* rax = address of cell 0 = q + 7*8*2 */
        leaq    112(%rsi), %rax
        xorq    %rcx, %rcx                      /* i = 0 */

        .p2align 4
.Lloop:
        /* d = |p(i+1) - p(i-1)|
           offsets relative to cell i base (rax):
             p(i)   = 32 ,  p(i+1) = 88 ,  p(i-1) = -24
             p(i+2) = 144,  p(i-2) = -80
             u(i)   =  8 ,  u(i+1) = 64 ,  gamma(i) = 40            */
        vmovsd  88(%rax), %xmm1
        vsubsd  -24(%rax), %xmm1, %xmm1
        vandpd  %xmm8, %xmm1, %xmm1              /* d */

        /* denom = max(|p(i+2) - p(i-2)|, 1e-99) */
        vmovsd  144(%rax), %xmm3
        vsubsd  -80(%rax), %xmm3, %xmm3
        vandpd  %xmm8, %xmm3, %xmm3
        vmaxsd  %xmm9, %xmm3, %xmm3

        vdivsd  %xmm3, %xmm1, %xmm5              /* b = d / denom */

        /* z = d / (gamma(i) * p(i)) */
        vmovsd  32(%rax), %xmm0
        vmulsd  40(%rax), %xmm0, %xmm0
        vdivsd  %xmm0, %xmm1, %xmm2              /* z */

        /* t1 = clamp((0.85 - b)/0.10, 0, 1) */
        vsubsd  %xmm5, %xmm10, %xmm5
        vdivsd  %xmm11, %xmm5, %xmm5
        vmaxsd  %xmm15, %xmm5, %xmm5
        vminsd  %xmm14, %xmm5, %xmm5

        /* t2 = min((0.75 - z)/0.50, 1) */
        vsubsd  %xmm2, %xmm12, %xmm2
        vdivsd  %xmm13, %xmm2, %xmm2
        vminsd  %xmm14, %xmm2, %xmm2

        /* f = min(max(t1, t2), 1) */
        vmaxsd  %xmm2, %xmm5, %xmm5
        vminsd  %xmm14, %xmm5, %xmm5

        /* select: u(i+1) < u(i) ? f : 1.0 */
        vmovsd  64(%rax), %xmm3
        vcmpltsd 8(%rax), %xmm3, %xmm3
        vblendvpd %xmm3, %xmm5, %xmm14, %xmm0

        vmovsd  %xmm0, (%rdx,%rcx,8)

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 3
.Labsmask:
        .quad   0x7fffffffffffffff
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc050:
        .double 0.50
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
