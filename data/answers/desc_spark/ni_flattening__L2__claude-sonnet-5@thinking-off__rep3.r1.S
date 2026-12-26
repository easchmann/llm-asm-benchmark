/* ni_flattening: void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: 7 doubles per cell, cell index i stored at offset 7*(i+2)*8 bytes
 * fields: 0=density 1=xvel 2=yvel 3=zvel 4=pressure 5=gamma 6=intenergy
 *
 * rdi = n, rsi = q, rdx = flat
 */
    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx

    xorq    %rcx, %rcx              /* i = 0 */

    movsd   .Leta(%rip), %xmm8      /* eta */
    movsd   .Lone(%rip), %xmm9      /* 1.0 */
    movsd   .Lzero(%rip), %xmm10    /* 0.0 */
    movsd   .Linv_b(%rip), %xmm11   /* 1/(0.85-0.75) = 10.0 */
    movsd   .Linv_z(%rip), %xmm12   /* 1/(0.75-0.25) = 2.0 */
    movsd   .Lc85(%rip), %xmm13     /* 0.85 */
    movsd   .Lc75(%rip), %xmm14     /* 0.75 */

.Lloop:
    /* compute base pointer for cell i: q + 7*(i+2)*8 */
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $7, %rax
    leaq    (%rsi, %rax, 8), %r8    /* r8 = &q[7*(i+2)] -> cell i base */

    /* pointers to cell i-2, i-1, i, i+1, i+2 */
    leaq    -112(%r8), %r9          /* cell i-2 base: -2*7*8=-112 */
    leaq    -56(%r8), %r10          /* cell i-1 base: -56 */
    leaq    56(%r8), %r11           /* cell i+1 base */
    leaq    112(%r8), %rbx          /* cell i+2 base */

    /* pressures are field index 4 -> offset 32 bytes */
    movsd   32(%r11), %xmm0         /* p_{i+1} */
    movsd   32(%r10), %xmm1         /* p_{i-1} */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    andpd   .Labs_mask(%rip), %xmm2  /* delta_p = |p_{i+1}-p_{i-1}| */

    movsd   32(%rbx), %xmm3         /* p_{i+2} */
    movsd   32(%r9), %xmm4          /* p_{i-2} */
    subsd   %xmm4, %xmm3
    andpd   .Labs_mask(%rip), %xmm3  /* |p_{i+2}-p_{i-2}| */

    /* denom = max(eta, |p_{i+2}-p_{i-2}|) */
    movapd  %xmm8, %xmm4
    maxsd   %xmm3, %xmm4

    /* b_i = delta_p / denom */
    movapd  %xmm2, %xmm5
    divsd   %xmm4, %xmm5

    /* Z_i = delta_p / (gamma_i * p_i) */
    movsd   40(%r8), %xmm6          /* gamma_i, offset 40 (field 5) */
    movsd   32(%r8), %xmm7          /* p_i */
    mulsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm0
    divsd   %xmm6, %xmm0            /* Z_i */

    /* a_i = max(0, min(1, (0.85 - b_i)*10.0)) */
    movapd  %xmm13, %xmm1
    subsd   %xmm5, %xmm1            /* 0.85 - b_i */
    mulsd   %xmm11, %xmm1
    minsd   %xmm9, %xmm1
    maxsd   %xmm10, %xmm1           /* a_i */

    /* term2 = min(1, (0.75 - Z_i)*2.0) */
    movapd  %xmm14, %xmm2
    subsd   %xmm0, %xmm2            /* 0.75 - Z_i */
    mulsd   %xmm12, %xmm2
    minsd   %xmm9, %xmm2            /* term2 */

    /* f_candidate = max(a_i, term2) */
    movapd  %xmm1, %xmm3
    maxsd   %xmm2, %xmm3

    /* condition: u_{i+1} < u_i  -> field 1, offset 8 */
    movsd   8(%r11), %xmm4          /* u_{i+1} */
    movsd   8(%r8), %xmm5           /* u_i */
    ucomisd %xmm5, %xmm4            /* compare u_{i+1} vs u_i */
    jae     .Lelse                  /* if u_{i+1} >= u_i -> f = 1 */

    movsd   %xmm3, (%rdx, %rcx, 8)
    jmp     .Lnext

.Lelse:
    movsd   %xmm9, (%rdx, %rcx, 8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    popq    %rbx
.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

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
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
