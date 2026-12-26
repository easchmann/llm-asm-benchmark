/* void ni_flattening(long n, const double *q, double *flat) */
/* GNU assembler, AT&T syntax, x86-64 System V */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    movq    %rdi, %rcx              /* loop counter = n */
    xorl    %eax, %eax              /* rax = 7*i  (element offset of cell base) */
.Lloop:
    /* dp = |P(i+1) - P(i-1)| */
    movsd   200(%rsi,%rax,8), %xmm0     /* P(i+1) */
    subsd    88(%rsi,%rax,8), %xmm0     /* - P(i-1) */
    andpd   .Labs(%rip), %xmm0          /* |dp| */
    movaps  %xmm0, %xmm1                /* xmm1 = dp */

    /* dp2 = |P(i+2) - P(i-2)| ; denominator = max(dp2, 1e-99) */
    movsd   256(%rsi,%rax,8), %xmm2     /* P(i+2) */
    subsd    32(%rsi,%rax,8), %xmm2     /* - P(i-2) */
    andpd   .Labs(%rip), %xmm2          /* |dp2| */
    maxsd   .Leps(%rip), %xmm2          /* xmm2 = dp2 > 1e-99 ? dp2 : 1e-99 */

    /* b = dp / den */
    movaps  %xmm1, %xmm3
    divsd   %xmm2, %xmm3                /* xmm3 = b */

    /* z = dp / (GAMC(i) * PRES(i)) */
    movsd   152(%rsi,%rax,8), %xmm4     /* GAMC(i) */
    mulsd   144(%rsi,%rax,8), %xmm4     /* GAMC(i) * PRES(i) */
    movaps  %xmm1, %xmm5
    divsd   %xmm4, %xmm5                /* xmm5 = z */

    /* a = clamp((0.85 - b) / 0.10, 0, 1) */
    movsd   .Lc085(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   .Lc010(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0
    maxsd   .Lzero(%rip), %xmm0         /* xmm0 = a */

    /* f = 1.0 */
    movsd   .Lone(%rip), %xmm6

    /* if (VELX(i+1) < VELX(i)) */
    movsd   176(%rsi,%rax,8), %xmm7     /* VELX(i+1) */
    comisd  120(%rsi,%rax,8), %xmm7     /* compare with VELX(i) */
    jae     .Lstore                     /* not below -> skip flattener */

    /* fz = min((0.75 - z) / 0.50, 1.0) */
    movsd   .Lc075(%rip), %xmm7
    subsd   %xmm5, %xmm7
    divsd   .Lc050(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7

    /* f = max(a, fz) */
    maxsd   %xmm0, %xmm7
    movaps  %xmm7, %xmm6

.Lstore:
    /* flat[i] = min(f, 1.0) */
    minsd   .Lone(%rip), %xmm6
    movsd   %xmm6, (%rdx)

    addq    $8, %rdx
    addq    $7, %rax                    /* advance one cell (7 doubles) */
    subq    $1, %rcx
    jnz     .Lloop
    ret
.Lend:
    .size   ni_flattening, .Lend - ni_flattening

    .section .rodata
    .align 16
.Labs:              .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Leps:              .double 1e-99
.Lc085:             .double 0.85
.Lc010:             .double 0.10
.Lc075:             .double 0.75
.Lc050:             .double 0.50
.Lone:              .double 1.0
.Lzero:             .double 0.0
