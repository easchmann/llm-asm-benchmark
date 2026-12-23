/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i (-2 <= i <= n+1) has 7 doubles at q[7*(i+2) + v]:
 *   v=0 density, v=1 x-velocity, v=2 y-velocity, v=3 z-velocity,
 *   v=4 pressure, v=5 gamma, v=6 internal energy per unit volume
 *
 * flat[i] for 0 <= i < n
 *
 * Delta p_i = |p_{i+1} - p_{i-1}|
 * b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|), eta = 1e-99
 * Z_i = Delta p_i / (gamma_i * p_i)
 * a_i = clamp01((0.85 - b_i) / 0.10)
 * f_i = clamp01((0.75 - Z_i)/0.50) max'd with a_i, if u_{i+1} < u_i
 *       else f_i = 1
 * flat_i = f_i
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %rcx          /* n */
    movq    %rsi, %rax          /* q base */
    movq    %rdx, %r8           /* flat base */

    /* constants */
    movsd   .Leta(%rip), %xmm8      /* eta = 1e-99 */
    movsd   .Lone(%rip), %xmm9      /* 1.0 */
    movsd   .Lzero(%rip), %xmm10    /* 0.0 */
    movsd   .Linv_b(%rip), %xmm11   /* 1/0.10 = 10.0 */
    movsd   .Linv_z(%rip), %xmm12   /* 1/0.50 = 2.0 */
    movsd   .Lc085(%rip), %xmm13    /* 0.85 */
    movsd   .Lc075(%rip), %xmm14    /* 0.75 */

    xorq    %r9, %r9            /* i = 0 */

.Lloop:
    /* compute addresses:
       cell (i+2) -> q + 7*(i+2+2)*8 = q + 56*(i+4)
       We need cells i-2, i-1, i, i+1, i+2 relative to q.
       cell index j maps to offset 7*(j+2)*8 = 56*(j+2) bytes.
    */
    movq    %r9, %rsi
    leaq    2(%rsi), %rdx       /* i+2 for cell index base in storage: j+2 */
    /* compute byte offset for cell i: 56*(i+2) */
    leaq    2(%r9), %rdi
    imulq   $56, %rdi, %rdi     /* offset of cell i */
    leaq    (%rax,%rdi), %r10   /* pointer to cell i */

    /* pointer to cell i-1 : offset - 56 */
    leaq    -56(%r10), %r11     /* cell i-1 */
    leaq    56(%r10), %r12      /* cell i+1 */
    leaq    -112(%r10), %r13    /* cell i-2 */
    leaq    112(%r10), %r14     /* cell i+2 */

    /* load pressures (offset 4*8=32 bytes within cell) */
    movsd   32(%r12), %xmm0     /* p_{i+1} */
    movsd   32(%r11), %xmm1     /* p_{i-1} */
    movsd   32(%r14), %xmm2     /* p_{i+2} */
    movsd   32(%r13), %xmm3     /* p_{i-2} */
    movsd   32(%r10), %xmm4     /* p_i */
    movsd   40(%r10), %xmm5     /* gamma_i */

    /* Delta p = |p_{i+1} - p_{i-1}| */
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0   /* xmm0 = Delta p */

    /* denom2 = |p_{i+2} - p_{i-2}| */
    subsd   %xmm3, %xmm2
    andpd   .Labs_mask(%rip), %xmm2   /* xmm2 = |p_{i+2}-p_{i-2}| */

    /* max(eta, denom2) */
    maxsd   %xmm8, %xmm2              /* xmm2 = max(eta, denom2) */

    /* b_i = Delta p / xmm2 */
    movapd  %xmm0, %xmm6
    divsd   %xmm2, %xmm6               /* xmm6 = b_i */

    /* gamma_i * p_i */
    mulsd   %xmm4, %xmm5                /* xmm5 = gamma_i * p_i */

    /* Z_i = Delta p / (gamma_i*p_i) */
    movapd  %xmm0, %xmm7
    divsd   %xmm5, %xmm7                /* xmm7 = Z_i */

    /* a_i = clamp01((0.85 - b_i)*10.0) */
    movapd  %xmm13, %xmm0               /* 0.85 */
    subsd   %xmm6, %xmm0                /* 0.85 - b_i */
    mulsd   %xmm11, %xmm0                /* *(1/0.10) */
    minsd   %xmm9, %xmm0                 /* min(1, .) */
    maxsd   %xmm10, %xmm0                /* max(0, .) -> a_i */

    /* term = clamp01((0.75 - Z_i)*2.0) */
    movapd  %xmm14, %xmm1               /* 0.75 */
    subsd   %xmm7, %xmm1                /* 0.75 - Z_i */
    mulsd   %xmm12, %xmm1                /* *(1/0.50) */
    minsd   %xmm9, %xmm1                 /* min(1, .) */
    maxsd   %xmm10, %xmm1                /* max(0, .) -> term */

    /* f_candidate = max(a_i, term) */
    maxsd   %xmm0, %xmm1                 /* xmm1 = f_candidate */

    /* load u_i and u_{i+1} (offset 1*8 = 8 bytes within cell) */
    movsd   8(%r10), %xmm2       /* u_i */
    movsd   8(%r12), %xmm3       /* u_{i+1} */

    /* compare u_{i+1} < u_i */
    comisd  %xmm2, %xmm3
    jb      .Lusef

    /* else f_i = 1.0 */
    movsd   %xmm9, (%r8,%r9,8)
    jmp     .Lnext

.Lusef:
    movsd   %xmm1, (%r8,%r9,8)

.Lnext:
    incq    %r9
    cmpq    %rcx, %r9
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Linv_b:
    .double 10.0
.Linv_z:
    .double 2.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
