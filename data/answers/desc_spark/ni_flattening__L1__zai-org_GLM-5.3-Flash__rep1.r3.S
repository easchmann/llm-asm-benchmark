/* ni_flattening(long n, const double *q, double *flat) */
/* GNU assembler, AT&T syntax, x86-64 System V Linux    */
/*                                                      */
/* q: 7 doubles per cell, cells -2 .. n+1.              */
/* All offsets below are BYTE offsets (element index*8).*/
/*                                                      */
/* With r8 = q + 144 = &q[7*i + 18] (pointer to p[i]):  */
/*   p[i]     = (%r8),   p[i+1] = 56(%r8),              */
/*   p[i-1]   = -56(%r8), p[i+2] = 112(%r8),            */
/*   p[i-2]   = -112(%r8), gamma[i] = 8(%r8)            */
/* With rcx = q + 120 = &q[7*i + 15] (pointer to u[i]): */
/*   u[i] = (%rcx), u[i+1] = 56(%rcx)                   */
/* Cell stride = 7*8 = 56 bytes.                        */
/* flat: n output doubles at rdx.                       */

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
    test   %rdi, %rdi
    jle    .Ldone
    lea    144(%rsi), %r8          /* r8 -> p[i]  = q[7i+18] */
    lea    120(%rsi), %rcx         /* rcx -> u[i] = q[7i+15] */
    mov    %rdi, %r10              /* loop counter           */
    lea    const_pool(%rip), %r9

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd  56(%r8), %xmm4
    subsd  -56(%r8), %xmm4
    andpd  (%r9), %xmm4            /* xmm4 = d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    movsd  112(%r8), %xmm1
    subsd  -112(%r8), %xmm1
    andpd  (%r9), %xmm1            /* xmm1 = |d2| */
    maxsd  16(%r9), %xmm1          /* max(d2, 1e-99) */

    /* b = d1 / max(d2, 1e-99) */
    movsd  %xmm4, %xmm0
    divsd  %xmm1, %xmm0            /* xmm0 = b */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd  24(%r9), %xmm2
    subsd  %xmm0, %xmm2
    divsd  32(%r9), %xmm2
    minsd  40(%r9), %xmm2          /* min(1, ...) */
    maxsd  64(%r9), %xmm2          /* max(0, ...)   -> xmm2 = a */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd  8(%r8), %xmm3
    mulsd  (%r8), %xmm3
    movsd  %xmm4, %xmm1
    divsd  %xmm3, %xmm1            /* xmm1 = z */

    /* t = min(1, (0.75 - z) / 0.50) */
    movsd  48(%r9), %xmm5
    subsd  %xmm1, %xmm5
    divsd  56(%r9), %xmm5
    minsd  40(%r9), %xmm5          /* xmm5 = t */

    /* when u[i+1] < u[i]: f = max(a, t), else f = 1.0 */
    movsd  (%rcx), %xmm6
    comisd 56(%rcx), %xmm6         /* compare u[i] with u[i+1] */
    ja     .Lbranch_taken          /* u[i] > u[i+1]  <=>  u[i+1] < u[i] */
    movsd  40(%r9), %xmm5          /* f = 1.0 */
    jmp    .Lstore
.Lbranch_taken:
    maxsd  %xmm2, %xmm5            /* f = max(a, t) */
    minsd  40(%r9), %xmm5          /* f = min(1, max(a, t)) */
.Lstore:
    /* flat[i] = min(1, f) */
    movsd  %xmm5, (%rdx)

    add    $56, %r8
    add    $56, %rcx
    add    $8, %rdx
    dec    %r10
    jne    .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

#if defined(__ELF__)
    .section .note.GNU-stack,"",@progbits
#endif
