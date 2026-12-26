/* ni_flattening: x86-64 SysV implementation using SSE2 scalar double ops.
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Memory layout: cell i's value v is at q[7*(i+2)+v], i.e. at byte
 * offset 56*(i+2) + 8*v from q.  For cell i the base pointer used below
 * is p_i = q + 56*(i+2) (a "virtual cell 0" offset), giving:
 *   density   : p_i + 0
 *   u (vx)    : p_i + 8
 *   p (pres.) : p_i + 32
 *   gamma     : p_i + 40
 * and for neighboring cells (offset by 56 bytes per cell index):
 *   p[i+1] = p_i + 56 + 32 = p_i + 88
 *   p[i-1] = p_i - 56 + 32 = p_i - 24
 *   p[i+2] = p_i + 112 + 32 = p_i + 144
 *   p[i-2] = p_i - 112 + 32 = p_i - 80
 *   u[i+1] = p_i + 56 + 8  = p_i + 64
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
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
c_eps:
    .double 1e-99

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax
    /* base pointer for cell i=0 : q + 56*(0+2) = q + 112 */
    leaq    112(%rsi), %r8
    movq    %rdx, %r9

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd   88(%r8), %xmm0
    movsd   -24(%r8), %xmm1
    subsd   %xmm1, %xmm0
    andpd   abs_mask(%rip), %xmm0        /* xmm0 = d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    movsd   144(%r8), %xmm1
    movsd   -80(%r8), %xmm2
    subsd   %xmm2, %xmm1
    andpd   abs_mask(%rip), %xmm1        /* xmm1 = d2 */

    /* b = d1 / max(d2, 1e-99) */
    movsd   %xmm1, %xmm2
    maxsd   c_eps(%rip), %xmm2           /* xmm2 = max(d2, eps) */
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3                  /* xmm3 = b */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   c_085(%rip), %xmm4
    subsd   %xmm3, %xmm4                  /* xmm4 = 0.85 - b */
    divsd   c_010(%rip), %xmm4            /* /0.10 */
    minsd   c_1(%rip), %xmm4
    maxsd   c_0(%rip), %xmm4              /* xmm4 = a */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   40(%r8), %xmm5                /* gamma[i] */
    mulsd   32(%r8), %xmm5                /* gamma[i]*p[i] */
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6                  /* xmm6 = z */

    /* default f = 1.0 */
    movsd   c_1(%rip), %xmm7

    /* if u[i+1] < u[i] : f = max(a, min(1, (0.75 - z)/0.50)) */
    movsd   64(%r8), %xmm8                /* u[i+1] */
    movsd   8(%r8), %xmm9                 /* u[i]   */
    ucomisd %xmm9, %xmm8                  /* flags: xmm8 vs xmm9 */
    jb      .Lcompute_f
    jmp     .Lstore_f

.Lcompute_f:
    movsd   c_075(%rip), %xmm10
    subsd   %xmm6, %xmm10                 /* 0.75 - z */
    divsd   c_050(%rip), %xmm10           /* /0.50 */
    minsd   c_1(%rip), %xmm10
    maxsd   %xmm4, %xmm10                 /* max(a, ...) */
    movsd   %xmm10, %xmm7

.Lstore_f:
    minsd   c_1(%rip), %xmm7
    movsd   %xmm7, (%r9)

    addq    $56, %r8
    addq    $8, %r9
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
