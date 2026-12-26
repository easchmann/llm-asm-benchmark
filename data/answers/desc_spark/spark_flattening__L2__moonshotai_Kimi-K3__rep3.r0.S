/* spark_flattening: compute flattening coefficients.
 *
 *   void spark_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat.
 * Only SSE2/AVX instructions are used, no calls.
 *
 * For each j we need, with r = q + 200 + 56*j (address of p_j):
 *   p_{j-2} = -112(r)   p_{j-1} = -56(r)   p_j = 0(r)
 *   p_{j+1} =   56(r)   p_{j+2} = 112(r)
 *   gamma_j = 8(r)      u_{j-1} = -80(r)   u_{j+1} = 32(r)
 */
    .text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    /* reserve a scratch buffer on the stack for f_j, j = -1 .. n
       (n+2 doubles, rounded up to a 16-byte multiple) */
    leaq 3(%rdi), %rax
    andq $-2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r9                 /* r9 = scratch array base */

    /* load constants into registers */
    vmovapd .Labsmask(%rip), %xmm10    /* 0x7fff... (absolute value) */
    vmovsd .Leta(%rip), %xmm15         /* eta = 1e-99 */
    vmovsd .Lc085(%rip), %xmm9         /* 0.85 */
    vmovsd .Lc075(%rip), %xmm8         /* 0.75 */
    vsubsd %xmm8, %xmm9, %xmm14        /* 0.85 - 0.75 */
    vsubsd .Lc025(%rip), %xmm8, %xmm13 /* 0.75 - 0.25 = 0.5 */
    vmovsd .Lone(%rip), %xmm12         /* 1.0 */
    vxorpd %xmm11, %xmm11, %xmm11      /* 0.0 */

    leaq 144(%rsi), %r8            /* r for j = -1 (q + 200 - 56) */
    leaq 2(%rdi), %r10             /* iteration count: n+2 */
    xorl %ecx, %ecx                /* k = j+1 = scratch index */
    .p2align 4
.Lf_j_loop:
    /* Delta p_j = |p_{j+1} - p_{j-1}| */
    vmovsd 56(%r8), %xmm0
    vsubsd -56(%r8), %xmm0, %xmm0
    vandpd %xmm10, %xmm0, %xmm0        /* xmm0 = Delta p_j */

    /* denominator of b_j: max(eta, |p_{j+2} - p_{j-2}|) */
    vmovsd 112(%r8), %xmm1
    vsubsd -112(%r8), %xmm1, %xmm1
    vandpd %xmm10, %xmm1, %xmm1        /* |p_{j+2} - p_{j-2}| */
    vmaxsd %xmm1, %xmm15, %xmm2        /* max(eta, ...) */

    vdivsd %xmm2, %xmm0, %xmm3         /* b_j = Delta p_j / max(...) */

    /* a_j = max(0, min(1, (0.85 - b_j)/(0.85 - 0.75))) */
    vsubsd %xmm3, %xmm9, %xmm4         /* 0.85 - b_j */
    vdivsd %xmm14, %xmm4, %xmm4
    vminsd %xmm4, %xmm12, %xmm5        /* min(1, ...) */
    vmaxsd %xmm11, %xmm5, %xmm5        /* a_j = max(0, ...) */

    /* Z_j = Delta p_j / (gamma_j * p_j) */
    vmovsd (%r8), %xmm6                /* p_j */
    vmulsd 8(%r8), %xmm6, %xmm6        /* gamma_j * p_j */
    vdivsd %xmm6, %xmm0, %xmm7         /* Z_j */

    /* min(1, (0.75 - Z_j)/(0.75 - 0.25)) */
    vsubsd %xmm7, %xmm8, %xmm1         /* 0.75 - Z_j */
    vdivsd %xmm13, %xmm1, %xmm1
    vminsd %xmm1, %xmm12, %xmm1        /* min(1, ...) */

    vmaxsd %xmm1, %xmm5, %xmm5         /* f1 = max(a_j, ...) */

    /* mask = (u_{j+1} < u_{j-1}) */
    vmovsd 32(%r8), %xmm2              /* u_{j+1} */
    vmovsd -80(%r8), %xmm3             /* u_{j-1} */
    vcmppd $1, %xmm3, %xmm2, %xmm2     /* LT predicate: all-ones if true */

    /* f_j = mask ? f1 : 1.0 */
    vandpd %xmm5, %xmm2, %xmm4         /* mask & f1 */
    vandnpd %xmm12, %xmm2, %xmm3       /* ~mask & 1.0 */
    vorpd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%rcx,8)         /* store f_j */

    addq $56, %r8
    incq %rcx
    cmpq %r10, %rcx
    jb .Lf_j_loop

    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    xorl %ecx, %ecx
    .p2align 4
.Lflat_loop:
    vmovsd (%r9,%rcx,8), %xmm0
    vminsd 8(%r9,%rcx,8), %xmm0, %xmm0
    vminsd 16(%r9,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jb .Lflat_loop

    /* release scratch buffer */
    leaq 3(%rdi), %rax
    andq $-2, %rax
    shlq $3, %rax
    addq %rax, %rsp
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
