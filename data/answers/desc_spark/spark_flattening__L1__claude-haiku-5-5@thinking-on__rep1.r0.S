/* spark_flattening(long n, const double *q, double *flat)
 * x86-64 SysV, GNU as (AT&T). Scalar SSE2 only; no calls.
 *
 * Cell c of q starts at q + 56*(c+3) bytes:
 *   +8  = x-velocity u, +32 = pressure p, +40 = gamma.
 * Register use:
 *   rbx  = pointer to cell i (q + 56*(i+3))
 *   r12  = i, r13 = n, r14 = flat
 *   xmm15 = m (running min for current i)
 *   xmm14 = 0.85, xmm13 = 0.85-0.75, xmm12 = 0.75, xmm11 = 0.75-0.25,
 *   xmm10 = 1e-99, xmm9 = 1.0, xmm8 = 0.0
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* One term of the j-loop, with j = i + \s, \s in {-1, 0, 1}. */
.macro JTERM s
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   (56*(\s+1)+32)(%rbx), %xmm0
    subsd   (56*(\s-1)+32)(%rbx), %xmm0
    andpd   .Labsmask(%rip), %xmm0          /* xmm0 = d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   (56*(\s+2)+32)(%rbx), %xmm1
    subsd   (56*(\s-2)+32)(%rbx), %xmm1
    andpd   .Labsmask(%rip), %xmm1          /* xmm1 = d2 */
    maxsd   %xmm10, %xmm1                   /* max(d2, 1e-99) */

    /* beta = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                    /* xmm2 = beta */

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   (56*(\s)+40)(%rbx), %xmm3
    mulsd   (56*(\s)+32)(%rbx), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4                    /* xmm4 = z */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    movapd  %xmm14, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm9, %xmm5
    maxsd   %xmm8, %xmm5                    /* xmm5 = f */

    /* if u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z)/(0.75 - 0.25)))
       else:               f = 1 */
    movsd   (56*(\s+1)+8)(%rbx), %xmm6
    ucomisd (56*(\s-1)+8)(%rbx), %xmm6      /* CF=1 iff u[j+1] < u[j-1] */
    jae     .Lelse\@
    movapd  %xmm12, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm9, %xmm6
    maxsd   %xmm6, %xmm5
    jmp     .Lend\@
.Lelse\@:
    movapd  %xmm9, %xmm5
.Lend\@:
    /* m = min(m, f) */
    minsd   %xmm5, %xmm15
.endm

spark_flattening:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r13                      /* n */
    movq    %rdx, %r14                      /* flat */
    xorl    %r12d, %r12d                    /* i = 0 */

    movsd   .Lc085(%rip), %xmm14            /* 0.85 */
    movsd   .Lc075(%rip), %xmm12            /* 0.75 */
    movapd  %xmm14, %xmm13
    subsd   %xmm12, %xmm13                  /* 0.85 - 0.75 */
    movapd  %xmm12, %xmm11
    subsd   .Lc025(%rip), %xmm11            /* 0.75 - 0.25 */
    movsd   .Lc1e99(%rip), %xmm10           /* 1e-99 */
    movsd   .Lone(%rip), %xmm9              /* 1.0 */
    xorpd   %xmm8, %xmm8                    /* 0.0 */

.Louter:
    cmpq    %r13, %r12
    jge     .Ldone

    /* rbx = q + 56*(i+3) */
    movq    %r12, %rax
    imulq   $56, %rax, %rax
    leaq    168(%rsi,%rax), %rbx

    movapd  %xmm9, %xmm15                   /* m = 1 */
    JTERM   -1
    JTERM   0
    JTERM   1

    movsd   %xmm15, (%r14,%r12,8)           /* flat[i] = m */
    incq    %r12
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lc1e99:
    .double 1e-99
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
