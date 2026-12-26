/* spark_flattening: flattening coefficient computation
 * void spark_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 *
 * For each cell i (0..n-1) and each j in {i-1, i, i+1}:
 *   d    = |p[j+1] - p[j-1]|
 *   beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
 *   z    = d / (gamma[j] * p[j])
 *   if u[j+1] < u[j-1]:
 *       val1 = clamp((0.85 - beta)/0.1, 0, 1)
 *       val2 = min(1, (0.75 - z)*2)
 *       val  = max(val1, val2)
 *   else:
 *       val  = 1
 *   flat[i] = min over j of val
 *
 * Byte offsets (cell c, field v): q[8*(7*(c+3)+v)]
 *   pressure (v=4): 56*c + 200
 *   gamma    (v=5): 56*c + 208
 *   x-vel    (v=1): 56*c + 176
 * With base = q + 56*j + 200 (address of p[j]):
 *   p[j+1] : +56      p[j-1] : -56
 *   p[j+2] : +112     p[j-2] : -112
 *   gamma[j]: +8
 *   u[j-1]  : -80     u[j+1] : +32
 */

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Ltiny:
    .double 1e-99
.Lbig:
    .double 1e99
.Lp85:
    .double 0.85
.Lp75:
    .double 0.75
.Lp1:
    .double 0.1

    .text
    .globl spark_flattening

/* Macro FLATVAL base:
 *  base = address of p[j] (byte q + 56*j + 200)
 *  clobbers xmm0..xmm6, computes value for cell j in xmm0,
 *  folds it into running minimum in xmm7.
 */
.macro FLATVAL base
    /* d = |p[j+1] - p[j-1]| */
    movsd   56(\base), %xmm1
    subsd  -56(\base), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    /* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
    movsd   112(\base), %xmm2
    subsd  -112(\base), %xmm2
    andpd   .Labs_mask(%rip), %xmm2
    maxsd   .Ltiny(%rip), %xmm2
    /* beta = d / denom */
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3
    /* z = d / (gamma[j] * p[j]) */
    movsd   (\base), %xmm4
    movsd   8(\base), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm1, %xmm6
    divsd   %xmm5, %xmm6
    /* val1 = clamp((0.85 - beta)/0.1, 0, 1) */
    movsd   .Lp85(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   .Lp1(%rip), %xmm0
    maxsd   .Lzero(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0
    /* val2 = min(1, (0.75 - z)*2) */
    movsd   .Lp75(%rip), %xmm2
    subsd   %xmm6, %xmm2
    addsd   %xmm2, %xmm2
    minsd   .Lone(%rip), %xmm2
    /* if u[j+1] < u[j-1]: val = max(val1, val2), else val = 1 */
    movsd   -80(\base), %xmm5
    comisd  32(\base), %xmm5
    jbe     .Lflat_one\@
    maxsd   %xmm2, %xmm0
    jmp     .Lflat_end\@
.Lflat_one\@:
    movsd   .Lone(%rip), %xmm0
.Lflat_end\@:
    /* fold into running minimum */
    minsd   %xmm0, %xmm7
.endm

spark_flattening:
    test    %rdi, %rdi
    jle     .Ldone
    mov     %rdi, %rax              /* rax = n */
    mov     %rsi, %rcx              /* rcx = q */
    xor     %r8d, %r8d              /* r8  = i = 0 */
.Lloop:
    /* r9 = q + 56*i + 200  = address of p[i] */
    imul    $56, %r8, %r9
    lea     200(%rcx,%r9), %r9
    /* running minimum initialized to a huge value */
    movsd   .Lbig(%rip), %xmm7
    /* j = i-1 */
    lea     -56(%r9), %r10
    FLATVAL %r10
    /* j = i */
    FLATVAL %r9
    /* j = i+1 */
    lea     56(%r9), %r10
    FLATVAL %r10
    /* store flat[i] */
    movsd   %xmm7, (%rdx)
    add     $8, %rdx
    add     $1, %r8
    cmp     %rax, %r8
    jne     .Lloop
.Ldone:
    ret
