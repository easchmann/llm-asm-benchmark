/*
 * void spark_flattening(long n, const double *q, double *flat)
 * SysV AMD64: rdi = n, rsi = q, rdx = flat
 *
 * Cell k, field v of q is at byte offset 56*(k+3) + 8*v.
 * Fields: 0 density, 1 u, 2 v, 3 w, 4 pressure, 5 gamma, 6 energy.
 */

    .text

/*
 * BODY t : process neighbour j = i + t
 *   r10  = address of cell i (field 0)
 *   xmm12 = 0.85 - 0.75, xmm15 = running m
 * Clobbers xmm0-xmm8.
 * Defined before use, since GNU as requires macros to be defined first.
 */
    .macro BODY t
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   (56*((\t)+1)+32)(%r10), %xmm0
    subsd   (56*((\t)-1)+32)(%r10), %xmm0
    andpd   .LCABS(%rip), %xmm0         /* xmm0 = d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   (56*((\t)+2)+32)(%r10), %xmm1
    subsd   (56*((\t)-2)+32)(%r10), %xmm1
    andpd   .LCABS(%rip), %xmm1         /* xmm1 = d2 */

    /* den = max(d2, 1e-99) */
    movsd   .LCTINY(%rip), %xmm2
    maxsd   %xmm1, %xmm2

    /* beta = d1 / den */
    movapd  %xmm0, %xmm1
    divsd   %xmm2, %xmm1                /* xmm1 = beta */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    movsd   .LC085(%rip), %xmm2
    subsd   %xmm1, %xmm2                /* 0.85 - beta */
    divsd   %xmm12, %xmm2
    movsd   .LCONE(%rip), %xmm3
    minsd   %xmm2, %xmm3                /* min(1, x) */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm3, %xmm4                /* xmm4 = f */

    /* if u[j+1] < u[j-1] then refine f, else f = 1 */
    movsd   (56*((\t)+1)+8)(%r10), %xmm5
    ucomisd (56*((\t)-1)+8)(%r10), %xmm5
    jae     2f                          /* not less -> f = 1 */

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   (56*(\t)+40)(%r10), %xmm5   /* gamma[j] */
    mulsd   (56*(\t)+32)(%r10), %xmm5   /* * p[j] */
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6                /* xmm6 = z */

    /* g = max(f, min(1, (0.75 - z) / (0.75 - 0.25))) */
    movsd   .LC075(%rip), %xmm7
    subsd   %xmm6, %xmm7                /* 0.75 - z */
    divsd   .LC05(%rip), %xmm7          /* / 0.5 */
    movsd   .LCONE(%rip), %xmm8
    minsd   %xmm7, %xmm8                /* min(1, ...) */
    maxsd   %xmm8, %xmm4                /* f = max(f, ...) */
    jmp     3f

2:  movsd   .LCONE(%rip), %xmm4         /* f = 1 */

3:  minsd   %xmm4, %xmm15               /* m = min(m, f) */
    .endm

    .globl spark_flattening
    .type  spark_flattening, @function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .LC085(%rip), %xmm12
    subsd   .LC075(%rip), %xmm12        /* xmm12 = 0.85 - 0.75 */

    xorl    %ecx, %ecx                  /* i = 0 */
    leaq    168(%rsi), %r10             /* r10 = &cell[0] = q + 56*3 */

.Lloop:
    movsd   .LCONE(%rip), %xmm15        /* m = 1 */
    BODY    -1
    BODY    0
    BODY    1
    movsd   %xmm15, (%rdx)              /* flat[i] = m */
    addq    $8, %rdx
    addq    $56, %r10
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .balign 16
.LCABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC05:   .double 0.5
.LCONE:  .double 1.0
.LCTINY: .double 1e-99

    .section .note.GNU-stack,"",@progbits
