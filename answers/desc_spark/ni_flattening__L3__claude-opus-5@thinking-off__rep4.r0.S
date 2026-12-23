/* ni_flattening: scalar implementation
 * void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cell index j in [-2, n+1] at q[7*(j+2)+v]
 *   v=0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* Load constants into registers */
        vmovsd  .LC_p85(%rip), %xmm8        /* 0.85        */
        vmovsd  .LC_i10(%rip), %xmm9        /* 1/0.10 = 10 */
        vmovsd  .LC_p75(%rip), %xmm10       /* 0.75        */
        vmovsd  .LC_i50(%rip), %xmm11       /* 1/0.50 = 2  */
        vmovsd  .LC_one(%rip), %xmm12       /* 1.0         */
        vxorpd  %xmm13, %xmm13, %xmm13      /* 0.0         */
        vmovsd  .LC_tiny(%rip), %xmm14      /* 1e-99       */
        vmovsd  .LC_absm(%rip), %xmm15      /* abs mask    */

        /* rsi currently points at cell -2 (q[0]).
         * Make rax point at cell 0 base: q + 7*2*8 = q + 112 */
        leaq    112(%rsi), %rax
        xorl    %ecx, %ecx                  /* i = 0 */

        /* Byte offsets relative to cell-i base (rax):
         *   cell i-2 : -112,  cell i-1 : -56, cell i : 0,
         *   cell i+1 : +56,   cell i+2 : +112
         * field offsets: velocity +8, pressure +32, gamma +40
         */
.Lloop:
        /* d = |P(i+1) - P(i-1)| */
        vmovsd  56+32(%rax), %xmm0          /* P(i+1) */
        vsubsd  -56+32(%rax), %xmm0, %xmm0  /* - P(i-1) */
        vandpd  %xmm15, %xmm0, %xmm0        /* d */

        /* den = max(|P(i+2) - P(i-2)|, 1e-99) */
        vmovsd  112+32(%rax), %xmm1         /* P(i+2) */
        vsubsd  -112+32(%rax), %xmm1, %xmm1 /* - P(i-2) */
        vandpd  %xmm15, %xmm1, %xmm1
        vmaxsd  %xmm14, %xmm1, %xmm1        /* den >= 1e-99 */

        /* b = d / den */
        vdivsd  %xmm1, %xmm0, %xmm2

        /* z = d / (gamma(i) * P(i)) */
        vmovsd  40(%rax), %xmm3             /* gamma(i) */
        vmulsd  32(%rax), %xmm3, %xmm3      /* * P(i) */
        vdivsd  %xmm3, %xmm0, %xmm3         /* z */

        /* t1 = clamp((0.85 - b) / 0.10, 0, 1) */
        vsubsd  %xmm2, %xmm8, %xmm4         /* 0.85 - b */
        vmulsd  %xmm9, %xmm4, %xmm4         /* * 10 */
        vmaxsd  %xmm13, %xmm4, %xmm4        /* >= 0 */
        vminsd  %xmm12, %xmm4, %xmm4        /* <= 1 */

        /* t2 = min((0.75 - z) / 0.50, 1) */
        vsubsd  %xmm3, %xmm10, %xmm5        /* 0.75 - z */
        vmulsd  %xmm11, %xmm5, %xmm5        /* * 2 */
        vminsd  %xmm12, %xmm5, %xmm5        /* <= 1 */

        /* r = min(max(t1, t2), 1) */
        vmaxsd  %xmm5, %xmm4, %xmm6
        vminsd  %xmm12, %xmm6, %xmm6

        /* select: if U(i+1) < U(i) use r, else 1.0 */
        vmovsd  56+8(%rax), %xmm7           /* U(i+1) */
        vcmpltsd 8(%rax), %xmm7, %xmm7      /* mask = U(i+1) < U(i) */
        vblendvpd %xmm7, %xmm6, %xmm12, %xmm6

        vmovsd  %xmm6, (%rdx)

        addq    $56, %rax                   /* next cell (7*8 bytes) */
        addq    $8, %rdx
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  8
.LC_p85: .double 0.85
.LC_i10: .double 10.0
.LC_p75: .double 0.75
.LC_i50: .double 2.0
.LC_one: .double 1.0
.LC_tiny: .double 1e-99
.LC_absm: .quad 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
