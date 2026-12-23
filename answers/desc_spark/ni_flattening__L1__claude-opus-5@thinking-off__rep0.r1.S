    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone

    /* Load constants */
    vmovsd  .Lc_one(%rip),   %xmm8      /* 1.0 */
    vmovsd  .Lc_tiny(%rip),  %xmm9      /* 1e-99 */
    vmovsd  .Lc_085(%rip),   %xmm10     /* 0.85 */
    vmovsd  .Lc_inv010(%rip),%xmm11     /* 10.0 */
    vmovsd  .Lc_075(%rip),   %xmm12     /* 0.75 */
    vmovsd  .Lc_inv050(%rip),%xmm13     /* 2.0 */
    vxorpd  %xmm14, %xmm14, %xmm14      /* 0.0 */
    vmovsd  .Lc_absmask(%rip), %xmm15   /* 0x7fffffffffffffff */

    xorq    %rcx, %rcx                  /* i = 0 */
    movq    %rsi, %rax                  /* base = q + 56*i */

.Lloop:
    /* d1 = |p(i+1) - p(i-1)| */
    vmovsd  200(%rax), %xmm0
    vsubsd  88(%rax),  %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0

    /* d2 = |p(i+2) - p(i-2)| */
    vmovsd  256(%rax), %xmm1
    vsubsd  32(%rax),  %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1

    /* b = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm2

    /* z = d1 / (gamma(i) * p(i)) */
    vmovsd  152(%rax), %xmm3
    vmulsd  144(%rax), %xmm3, %xmm3
    vdivsd  %xmm3, %xmm0, %xmm3

    /* a = max(0, min(1, (0.85 - b) * 10)) */
    vmovapd %xmm10, %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm11, %xmm4, %xmm4
    vminsd  %xmm8, %xmm4, %xmm4
    vmaxsd  %xmm14, %xmm4, %xmm4

    /* f = 1 */
    vmovapd %xmm8, %xmm5

    /* candidate = max(a, min(1, (0.75 - z) * 2)) */
    vmovapd %xmm12, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6
    vminsd  %xmm8, %xmm6, %xmm6
    vmaxsd  %xmm4, %xmm6, %xmm6

    /* select candidate when u(i+1) < u(i) */
    vmovsd  176(%rax), %xmm7
    vcmpltsd 120(%rax), %xmm7, %xmm7
    vblendvpd %xmm7, %xmm6, %xmm5, %xmm5

    /* flat(i) = min(1, f) */
    vminsd  %xmm8, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)

    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc_one:
    .quad 0x3ff0000000000000
.Lc_tiny:
    .quad 0x2b2bff2ee48e0530
.Lc_085:
    .quad 0x3feb333333333333
.Lc_inv010:
    .quad 0x4024000000000000
.Lc_075:
    .quad 0x3fe8000000000000
.Lc_inv050:
    .quad 0x4000000000000000
.Lc_absmask:
    .quad 0x7fffffffffffffff
