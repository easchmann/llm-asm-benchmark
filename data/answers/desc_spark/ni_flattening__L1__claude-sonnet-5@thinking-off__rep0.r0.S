/* void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: 7 doubles per cell, cell i at index 7*(i+2):
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int-energy
 *
 * rdi = n, rsi = q, rdx = flat
 */
    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx              /* i = 0 */

    movsd   .Lone(%rip), %xmm8
    movsd   .Lzero(%rip), %xmm9
    movsd   .Ltiny(%rip), %xmm10    /* 1e-99 */
    movsd   .Lc085(%rip), %xmm11    /* 0.85 */
    movsd   .Lc010(%rip), %xmm12    /* 0.10 */
    movsd   .Lc075(%rip), %xmm13    /* 0.75 */
    movsd   .Lc050(%rip), %xmm14    /* 0.50 */

.Lloop:
    /* base offset for cell i in bytes: 7*(i+2)*8 = 56*i + 112 */
    movq    %rcx, %rax
    imulq   $56, %rax
    addq    $112, %rax              /* offset of cell i */

    /* pressure offset within cell = 4*8 = 32 */
    /* cell i+1 offset = rax+56, cell i-1 offset = rax-56 */
    /* cell i+2 offset = rax+112, cell i-2 offset = rax-112 */

    movsd   32(%rsi,%rax), %xmm0     /* p[i] */
    movsd   32+56(%rsi,%rax), %xmm1  /* p[i+1] */
    movsd   32-56(%rsi,%rax), %xmm2  /* p[i-1] */
    movsd   32+112(%rsi,%rax), %xmm3 /* p[i+2] */
    movsd   32-112(%rsi,%rax), %xmm4 /* p[i-2] */

    /* d1 = |p[i+1]-p[i-1]| */
    movapd  %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    andpd   .Labsmask(%rip), %xmm5   /* d1 */

    /* d2 = |p[i+2]-p[i-2]| */
    movapd  %xmm3, %xmm6
    subsd   %xmm4, %xmm6
    andpd   .Labsmask(%rip), %xmm6   /* d2 */

    /* max(d2, tiny) */
    maxsd   %xmm10, %xmm6

    /* b = d1/d2 */
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7             /* b */

    /* a = clamp((0.85-b)/0.10, 0,1) */
    movapd  %xmm11, %xmm0
    subsd   %xmm7, %xmm0             /* 0.85-b */
    divsd   %xmm12, %xmm0            /* /0.10 */
    minsd   %xmm8, %xmm0
    maxsd   %xmm9, %xmm0             /* a */

    /* gamma[i] */
    movsd   40(%rsi,%rax), %xmm1     /* gamma[i] */
    movsd   32(%rsi,%rax), %xmm2     /* p[i] again */
    mulsd   %xmm2, %xmm1             /* gamma[i]*p[i] */
    movapd  %xmm5, %xmm3             /* d1 */
    divsd   %xmm1, %xmm3             /* z = d1/(gamma[i]*p[i]) */

    /* f = 1 initially */
    movsd   .Lone(%rip), %xmm4       /* f */

    /* u[i+1] and u[i] : x-vel is offset 1*8=8 */
    movsd   8+56(%rsi,%rax), %xmm5   /* u[i+1] */
    movsd   8(%rsi,%rax), %xmm6      /* u[i] */
    comisd  %xmm6, %xmm5
    jae     .Lskip_f

    /* f = clamp((0.75-z)/0.50, a, 1) */
    movapd  .Lc075(%rip), %xmm1
    subsd   %xmm3, %xmm1
    divsd   .Lc050(%rip), %xmm1
    minsd   .Lone(%rip), %xmm1
    maxsd   %xmm0, %xmm1             /* max(a, ...) */
    movapd  %xmm1, %xmm4

.Lskip_f:
    minsd   .Lone(%rip), %xmm4       /* flat = min(1,f) */

    movsd   %xmm4, (%rdx,%rcx,8)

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
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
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
