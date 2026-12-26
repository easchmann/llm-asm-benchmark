/* ni_flattening: x86-64 SysV implementation
 *
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * q layout: cell i (for -2 <= i <= n+1) occupies 7 consecutive doubles
 * at q + 7*(i+2):
 *   [0] density, [1] ux, [2] uy, [3] uz, [4] pressure, [5] gamma, [6] energy
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
c_1e99:
    .double 1e-99
c_085:
    .double 0.85
c_010:
    .double 0.10
c_075:
    .double 0.75
c_050:
    .double 0.50
c_1:
    .double 1.0
c_0:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    xor     %rcx, %rcx          /* i = 0 */
    mov     %rsi, %rax
    add     $112, %rax          /* rax -> cell 0 record (q + 2*7*8) */

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone

    /* d1 = |p[i+1] - p[i-1]| */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   abs_mask(%rip), %xmm0        /* xmm0 = d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   abs_mask(%rip), %xmm1        /* xmm1 = d2 */

    /* xmm2 = max(d2, 1e-99) */
    movsd   %xmm1, %xmm2
    maxsd   c_1e99(%rip), %xmm2

    /* xmm3 = b = d1 / max(d2,1e-99) */
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3

    /* xmm4 = a = clamp01((0.85 - b)/0.10) */
    movsd   c_085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   c_010(%rip), %xmm4
    minsd   c_1(%rip), %xmm4
    maxsd   c_0(%rip), %xmm4

    /* xmm5 = gamma[i] * p[i] */
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5

    /* xmm6 = z = d1 / (gamma[i]*p[i]) */
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6

    /* default f = 1.0 */
    movsd   c_1(%rip), %xmm7

    /* if u[i+1] < u[i] : f = max(a, clamp01((0.75 - z)/0.50)) */
    movsd   64(%rax), %xmm8
    comisd  8(%rax), %xmm8
    jb      .Lcompute_f
    jmp     .Lskip

.Lcompute_f:
    movsd   c_075(%rip), %xmm9
    subsd   %xmm6, %xmm9
    divsd   c_050(%rip), %xmm9
    minsd   c_1(%rip), %xmm9
    maxsd   c_0(%rip), %xmm9          /* xmm9 = w */
    maxsd   %xmm4, %xmm9              /* xmm9 = max(w, a) */
    movsd   %xmm9, %xmm7              /* f = max(a, w) */

.Lskip:
    /* flat[i] = min(1, f) */
    minsd   c_1(%rip), %xmm7
    movsd   %xmm7, (%rdx)

    add     $56, %rax
    add     $8, %rdx
    inc     %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
