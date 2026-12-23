    .text
    .globl ni_flattening
    .type ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* rsi points at q, i.e. cell -2 base. */
    xorq    %rcx, %rcx              /* i = 0 */

    vmovsd  .Lc_tiny(%rip),  %xmm8  /* 1e-99 */
    vmovsd  .Lc_one(%rip),   %xmm9  /* 1.0 */
    vmovsd  .Lc_085(%rip),   %xmm10 /* 0.85 */
    vmovsd  .Lc_inv010(%rip),%xmm11 /* 1/0.10 */
    vmovsd  .Lc_075(%rip),   %xmm12 /* 0.75 */
    vmovsd  .Lc_inv050(%rip),%xmm13 /* 1/0.50 */
    vxorpd  %xmm14, %xmm14, %xmm14  /* 0.0 */
    vmovsd  .Lc_absmask(%rip), %xmm15

.Lloop:
    /* byte offset of cell i-2 base = 56*i */
    leaq    (%rcx,%rcx,8), %rax     /* 9*i   -- build 56*i */
    /* 56*i = 8*(7*i); compute 7*i = 8*i - i */
    movq    %rcx, %rax
    shlq    $3, %rax                /* 8*i */
    subq    %rcx, %rax              /* 7*i */
    shlq    $3, %rax                /* 56*i bytes */
    addq    %rsi, %rax              /* &q[7*i] = cell (i-2) base */

    /* pressures: offset of value 4 is +32 bytes within cell; cell stride 56 */
    vmovsd  32(%rax),   %xmm0       /* p[i-2] */
    vmovsd  88(%rax),   %xmm1       /* p[i-1] */
    vmovsd  144(%rax),  %xmm2       /* p[i]   */
    vmovsd  200(%rax),  %xmm3       /* p[i+1] */
    vmovsd  256(%rax),  %xmm4       /* p[i+2] */

    /* d1 = |p[i+1] - p[i-1]| */
    vsubsd  %xmm1, %xmm3, %xmm5
    vandpd  %xmm15, %xmm5, %xmm5    /* d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    vsubsd  %xmm0, %xmm4, %xmm6
    vandpd  %xmm15, %xmm6, %xmm6    /* d2 */

    /* b = d1 / max(d2, 1e-99) */
    vmaxsd  %xmm8, %xmm6, %xmm6
    vdivsd  %xmm6, %xmm5, %xmm6     /* b */

    /* z = d1 / (gamma[i] * p[i]) ; gamma[i] at cell i offset 5 -> 112+40 = 152 */
    vmovsd  152(%rax), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vdivsd  %xmm7, %xmm5, %xmm7     /* z */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vsubsd  %xmm6, %xmm10, %xmm6
    vmulsd  %xmm11, %xmm6, %xmm6
    vminsd  %xmm9,  %xmm6, %xmm6
    vmaxsd  %xmm14, %xmm6, %xmm6    /* a */

    /* f = 1 */
    vmovapd %xmm9, %xmm1

    /* if u[i+1] < u[i] : f = max(a, min(1, (0.75 - z)/0.50)) */
    /* u at offset 1 -> +8 bytes; cell i: 112+8 = 120 ; cell i+1: 168+8 = 176 */
    vmovsd  120(%rax), %xmm2        /* u[i]   */
    vmovsd  176(%rax), %xmm3        /* u[i+1] */

    vsubsd  %xmm7,  %xmm12, %xmm7
    vmulsd  %xmm13, %xmm7,  %xmm7
    vminsd  %xmm9,  %xmm7,  %xmm7
    vmaxsd  %xmm6,  %xmm7,  %xmm7   /* candidate f */

    vcmpltsd %xmm2, %xmm3, %xmm0    /* mask = (u[i+1] < u[i]) */
    vblendvpd %xmm0, %xmm7, %xmm1, %xmm1

    /* flat[i] = min(1, f) */
    vminsd  %xmm9, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.Lc_tiny:    .quad 0x2b2bff2ee48e0530   /* 1e-99 */
.Lc_one:     .double 1.0
.Lc_085:     .double 0.85
.Lc_inv010:  .double 10.0
.Lc_075:     .double 0.75
.Lc_inv050:  .double 2.0
    .align 16
.Lc_absmask: .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
