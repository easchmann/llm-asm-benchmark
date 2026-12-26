/* ni_flattening(long n, const double *q, double *flat) */
/* GNU assembler, AT&T syntax, x86-64 System V Linux    */
/*                                                      */
/* q: 7 doubles per cell, cells -2 .. n+1.              */
/* p[i]     = q[7*i + 18],  u[i]     = q[7*i + 15]      */
/* gamma[i] = q[7*i + 19]                               */
/* flat: n output doubles.                              */

    .section .rodata
    .align 16
const_pool:
abs_mask:                       /* sign-bit mask for doubles */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
c1em99: .double 1e-99           /* offset 16 */
c085:   .double 0.85            /* offset 24 */
c010:   .double 0.10            /* offset 32 */
c1:     .double 1.0             /* offset 40 */
c075:   .double 0.75            /* offset 48 */
c050:   .double 0.50            /* offset 56 */
c0:     .double 0.0             /* offset 64 */

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    test   rdi, rdi
    jle    .Ldone
    lea    r8,  [rsi+18]          /* r8 -> p[i]      */
    lea    rcx, [rsi+15]          /* rcx -> u[i]     */
    mov    r10, rdi               /* loop counter    */
    lea    r9,  [rip+const_pool]

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd  xmm4, [r8+7]
    subsd  xmm4, [r8-7]
    andpd  xmm4, [r9]              /* xmm4 = d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    movsd  xmm1, [r8+14]
    subsd  xmm1, [r8-14]
    andpd  xmm1, [r9]              /* xmm1 = |d2| */
    maxsd  xmm1, [r9+16]           /* max(d2, 1e-99) */

    /* b = d1 / max(d2, 1e-99) */
    movsd  xmm0, xmm4
    divsd  xmm0, xmm1              /* xmm0 = b */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd  xmm2, [r9+24]
    subsd  xmm2, xmm0
    divsd  xmm2, [r9+32]
    minsd  xmm2, [r9+40]           /* min(1, ...) */
    maxsd  xmm2, [r9+64]           /* max(0, ...)   -> xmm2 = a */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd  xmm3, [r8+1]
    mulsd  xmm3, [r8]
    movsd  xmm1, xmm4
    divsd  xmm1, xmm3              /* xmm1 = z */

    /* t = min(1, (0.75 - z) / 0.50) */
    movsd  xmm5, [r9+48]
    subsd  xmm5, xmm1
    divsd  xmm5, [r9+56]
    minsd  xmm5, [r9+40]           /* xmm5 = t */

    /* when u[i+1] < u[i]: f = max(a, t), else f = 1.0 */
    movsd  xmm6, [rcx]
    comisd xmm6, [rcx+7]
    ja     .Lbranch_taken
    movsd  xmm5, [r9+40]           /* f = 1.0 */
    jmp    .Lstore
.Lbranch_taken:
    maxsd  xmm5, xmm2              /* f = max(a, t) */
    minsd  xmm5, [r9+40]           /* f = min(1, f) */
.Lstore:
    /* flat[i] = min(1, f) */
    movsd  [rdx], xmm5

    add    r8, 56
    add    rcx, 56
    add    rdx, 8
    dec    r10
    jne    .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
