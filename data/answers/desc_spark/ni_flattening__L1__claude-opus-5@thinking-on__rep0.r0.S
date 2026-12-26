        .section .rodata
        .align 16
.LCabs:                         /* |x| mask */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LCtiny:
        .double 1e-99
.LCone:
        .double 1.0
.LC085:
        .double 0.85
.LC075:
        .double 0.75
.LC010:
        .double 0.10

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q (points at cell -2), rdx = flat */
        testq   %rdi, %rdi
        jle     .Lret

        vmovapd .LCabs(%rip), %xmm7     /* absolute-value mask      */
        vmovsd  .LCone(%rip), %xmm8     /* 1.0                      */
        vmovsd  .LC010(%rip), %xmm9     /* 0.10                     */
        vxorpd  %xmm10, %xmm10, %xmm10  /* 0.0                      */
        vmovsd  .LCtiny(%rip), %xmm11   /* 1e-99                    */
        vmovsd  .LC085(%rip), %xmm12    /* 0.85                     */
        vmovsd  .LC075(%rip), %xmm13    /* 0.75                     */

        xorl    %eax, %eax              /* i      */
        xorl    %ecx, %ecx              /* 56*i   */

        .align  16
.Lloop:
        /* d1 = |p[i+1] - p[i-1]| */
        vmovsd  200(%rsi,%rcx), %xmm0
        vsubsd  88(%rsi,%rcx), %xmm0, %xmm0
        vandpd  %xmm7, %xmm0, %xmm0

        /* d2m = max(|p[i+2] - p[i-2]|, 1e-99) */
        vmovsd  256(%rsi,%rcx), %xmm1
        vsubsd  32(%rsi,%rcx), %xmm1, %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vmaxsd  %xmm11, %xmm1, %xmm1

        /* b = d1 / d2m */
        vdivsd  %xmm1, %xmm0, %xmm2

        /* z = d1 / (gamma[i] * p[i]) */
        vmovsd  152(%rsi,%rcx), %xmm3
        vmulsd  144(%rsi,%rcx), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm0

        /* a = max(0, min(1, (0.85 - b) / 0.10)) */
        vsubsd  %xmm2, %xmm12, %xmm4
        vdivsd  %xmm9, %xmm4, %xmm4
        vminsd  %xmm8, %xmm4, %xmm4
        vmaxsd  %xmm10, %xmm4, %xmm4

        /* candidate = max(a, min(1, (0.75 - z) / 0.50)) */
        vsubsd  %xmm0, %xmm13, %xmm5
        vaddsd  %xmm5, %xmm5, %xmm5             /* /0.50 == *2 (exact) */
        vminsd  %xmm8, %xmm5, %xmm5
        vmaxsd  %xmm4, %xmm5, %xmm5

        /* mask = (u[i+1] < u[i]) ; f = mask ? candidate : 1.0 */
        vmovsd  176(%rsi,%rcx), %xmm6
        vcmpltsd 120(%rsi,%rcx), %xmm6, %xmm6
        vblendvpd %xmm6, %xmm5, %xmm8, %xmm5

        /* flat[i] = min(1, f) */
        vminsd  %xmm8, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdx,%rax,8)

        addq    $56, %rcx
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lloop

.Lret:
        ret
        .size   ni_flattening, .-ni_flattening
        .section .note.GNU-stack,"",@progbits
