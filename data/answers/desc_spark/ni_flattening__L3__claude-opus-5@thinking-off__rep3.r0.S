/* call-id: 764008 */
/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q (points at cell -2), rdx = flat
 *   cell i, slot v  ->  q[7*(i+2)+v]
 *   slots: 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 eint
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdx, %rcx               /* rcx = flat */
        addq    $112, %rsi               /* rsi = &q[7*(0+2)] : cell 0 */

        vmovsd  .Lc_tiny(%rip), %xmm8    /* 1e-99      */
        vmovsd  .Lc_085(%rip), %xmm9     /* 0.85       */
        vmovsd  .Lc_010(%rip), %xmm10    /* 0.10       */
        vmovsd  .Lc_075(%rip), %xmm11    /* 0.75       */
        vmovsd  .Lc_050(%rip), %xmm12    /* 0.50       */
        vmovsd  .Lc_one(%rip),  %xmm13   /* 1.0        */
        vxorpd  %xmm14, %xmm14, %xmm14   /* 0.0        */
        vmovsd  .Lc_absm(%rip), %xmm15   /* 0x7fff...  */

        xorl    %eax, %eax               /* i = 0 */

.Lloop:
        leaq    (%rax,%rax,6), %r8       /* 7*i          */
        shlq    $3, %r8                  /* 56*i bytes   */
        addq    %rsi, %r8                /* &q[7*(i+2)]  */

        vmovapd %xmm13, %xmm7            /* default flat = 1.0 */

        /* compute only when u(i+1) < u(i) */
        vmovsd  8(%r8), %xmm1            /* u(i)   */
        vcomisd 64(%r8), %xmm1           /* u(i) vs u(i+1) */
        jbe     .Lstore                  /* u(i) <= u(i+1) or unordered */

        /* d = |p(i+1) - p(i-1)| */
        vmovsd  88(%r8), %xmm0           /* p(i+1) = +56+32 */
        vsubsd  -24(%r8), %xmm0, %xmm0   /* p(i-1) = -56+32 */
        vandpd  %xmm15, %xmm0, %xmm0

        /* den = max(|p(i+2) - p(i-2)|, 1e-99) */
        vmovsd  144(%r8), %xmm1          /* p(i+2) = +112+32 */
        vsubsd  -80(%r8), %xmm1, %xmm1   /* p(i-2) = -112+32 */
        vandpd  %xmm15, %xmm1, %xmm1
        vmaxsd  %xmm8, %xmm1, %xmm1

        /* term1 = clamp01( (0.85 - d/den) / 0.10 ) */
        vdivsd  %xmm1, %xmm0, %xmm2      /* b */
        vsubsd  %xmm2, %xmm9, %xmm2
        vdivsd  %xmm10, %xmm2, %xmm2
        vminsd  %xmm13, %xmm2, %xmm2
        vmaxsd  %xmm14, %xmm2, %xmm2

        /* term2 = min( (0.75 - d/(gamma(i)*p(i))) / 0.50 , 1 ) */
        vmovsd  40(%r8), %xmm3           /* gamma(i) */
        vmulsd  32(%r8), %xmm3, %xmm3    /* * p(i)   */
        vdivsd  %xmm3, %xmm0, %xmm3      /* z */
        vsubsd  %xmm3, %xmm11, %xmm3
        vdivsd  %xmm12, %xmm3, %xmm3
        vminsd  %xmm13, %xmm3, %xmm3

        /* flat = min( max(term1, term2), 1 ) */
        vmaxsd  %xmm3, %xmm2, %xmm7
        vminsd  %xmm13, %xmm7, %xmm7

.Lstore:
        vmovsd  %xmm7, (%rcx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Ldone:
        ret

        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  8
.Lc_tiny:  .quad   0x2970B0EA2DEC5B06      /* 1e-99 */
.Lc_085:   .double 0.85
.Lc_010:   .double 0.10
.Lc_075:   .double 0.75
.Lc_050:   .double 0.50
.Lc_one:   .double 1.0
.Lc_absm:  .quad   0x7FFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
