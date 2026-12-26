/* ni_flattening: compute flattening coefficients
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i occupies q[7*(i+2) + v], v in:
 *   0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy per unit volume
 *
 * Delta p_i = |p_{i+1} - p_{i-1}|
 * b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|),  eta = 1e-99
 * Z_i = Delta p_i / (gamma_i * p_i)
 * a_i = clamp01((0.85 - b_i) / 0.10)
 * f_i = max(a_i, clamp01((0.75 - Z_i)/0.50)) if u_{i+1} < u_i, else 1
 * flat_i = f_i
 */

    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Leta(%rip), %xmm8        /* eta */
    movsd   .Lc085(%rip), %xmm9       /* 0.85 */
    movsd   .Lc075hi(%rip), %xmm10    /* 0.75 (for Z) */
    movsd   .Linv010(%rip), %xmm11    /* 1/0.10 */
    movsd   .Linv050(%rip), %xmm12    /* 1/0.50 */
    movsd   .Lzero(%rip), %xmm13
    movsd   .Lone(%rip), %xmm14

    xorq    %rcx, %rcx                /* i = 0 */

.Lloop:
    /* compute base offset for cell i: index (i+2), *7 doubles *8 bytes = *56 */
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax           /* byte offset of cell i within q */

    /* pressure offset = base + 4*8 = base+32 */
    /* load p_{i-2}, p_{i-1}, p_{i+1}, p_{i+2} */
    movq    %rax, %r8
    subq    $112, %r8                 /* offset of cell i-2 */
    movsd   32(%rsi,%r8), %xmm0       /* p_{i-2} */

    movq    %rax, %r9
    subq    $56, %r9                  /* offset of cell i-1 */
    movsd   32(%rsi,%r9), %xmm1       /* p_{i-1} */

    movq    %rax, %r10
    addq    $56, %r10                 /* offset of cell i+1 */
    movsd   32(%rsi,%r10), %xmm2      /* p_{i+1} */

    movq    %rax, %r11
    addq    $112, %r11                /* offset of cell i+2 */
    movsd   32(%rsi,%r11), %xmm3      /* p_{i+2} */

    /* p_i and gamma_i */
    movsd   32(%rsi,%rax), %xmm4      /* p_i */
    movsd   40(%rsi,%rax), %xmm5      /* gamma_i */

    /* u_i and u_{i+1} */
    movsd   8(%rsi,%rax), %xmm6       /* u_i */
    movsd   8(%rsi,%r10), %xmm7       /* u_{i+1} */

    /* Delta p = |p_{i+1} - p_{i-1}| */
    movapd  %xmm2, %xmm15
    subsd   %xmm1, %xmm15
    andpd   .Labsmask(%rip), %xmm15   /* xmm15 = Delta p */

    /* denom = |p_{i+2} - p_{i-2}| */
    movapd  %xmm3, %xmm0
    subsd   %xmm0, %xmm0              /* placeholder, will redo properly below */

    /* redo denom computation cleanly using xmm3 (p_{i+2}) and reloaded p_{i-2} */
    /* we destroyed xmm0 above by mistake; reload p_{i-2} */
    movsd   32(%rsi,%r8), %xmm0
    movapd  %xmm3, %xmm1
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1    /* xmm1 = |p_{i+2}-p_{i-2}| */

    maxsd   %xmm8, %xmm1              /* max(eta, denom) */

    movapd  %xmm15, %xmm2
    divsd   %xmm1, %xmm2              /* b_i = Delta p / denom */

    /* Z_i = Delta p / (gamma_i * p_i) */
    movapd  %xmm5, %xmm3
    mulsd   %xmm4, %xmm3              /* gamma_i * p_i */
    movapd  %xmm15, %xmm4
    divsd   %xmm3, %xmm4              /* Z_i */

    /* a_i = clamp01((0.85 - b_i)/0.10) */
    movapd  %xmm9, %xmm3
    subsd   %xmm2, %xmm3              /* 0.85 - b_i */
    mulsd   %xmm11, %xmm3             /* /0.10 */
    maxsd   %xmm13, %xmm3
    minsd   %xmm14, %xmm3             /* a_i */

    /* second = clamp01((0.75 - Z_i)/0.50) */
    movapd  %xmm10, %xmm5
    subsd   %xmm4, %xmm5              /* 0.75 - Z_i */
    mulsd   %xmm12, %xmm5             /* /0.50 */
    maxsd   %xmm13, %xmm5
    minsd   %xmm14, %xmm5             /* second */

    /* f_candidate = max(a_i, second) */
    maxsd   %xmm3, %xmm5              /* xmm5 = f_candidate */

    /* compare u_{i+1} < u_i ? */
    comisd  %xmm6, %xmm7              /* compare u_{i+1}, u_i ; flags for xmm7 vs xmm6 */
    jb      .Luse_candidate
    movsd   %xmm14, %xmm5             /* f = 1 */

.Luse_candidate:
    movsd   %xmm5, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Leta:
    .double 1.0e-99
.Lc085:
    .double 0.85
.Lc075hi:
    .double 0.75
.Linv010:
    .double 10.0
.Linv050:
    .double 2.0
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
