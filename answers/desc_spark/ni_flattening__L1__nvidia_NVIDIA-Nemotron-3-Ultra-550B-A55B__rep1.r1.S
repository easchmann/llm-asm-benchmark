.section .rodata
.align 8
const_1e_99: .double 1e-99
const_0_85: .double 0.85
const_0_10: .double 0.10
const_0_75: .double 0.75
const_0_50: .double 0.50
const_1_0: .double 1.0
sign_mask: .quad 0x7fffffffffffffff

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Load constants into XMM registers */
    movsd const_1e_99(%rip), %xmm9
    movsd const_0_85(%rip), %xmm10
    movsd const_0_10(%rip), %xmm11
    movsd const_0_75(%rip), %xmm12
    movsd const_0_50(%rip), %xmm13
    movsd const_1_0(%rip), %xmm14
    movsd sign_mask(%rip), %xmm15

    /* rdi = n, rsi = q, rdx = flat */
    testq %rdi, %rdi
    jz .Lend

.Lloop:
    /* Load primitive values for cell i (q_i points to cell i-2 base) */
    movsd 32(%rsi), %xmm1      /* p[i-2] */
    movsd 88(%rsi), %xmm2      /* p[i-1] */
    movsd 144(%rsi), %xmm3     /* p[i]   */
    movsd 200(%rsi), %xmm4     /* p[i+1] */
    movsd 256(%rsi), %xmm5     /* p[i+2] */
    movsd 120(%rsi), %xmm6     /* u[i]   */
    movsd 176(%rsi), %xmm7     /* u[i+1] */
    movsd 152(%rsi), %xmm8     /* gamma[i] */

    /* d1 = |p[i+1] - p[i-1]| */
    movsd %xmm4, %xmm0
    subsd %xmm2, %xmm0
    andpd %xmm15, %xmm0        /* xmm0 = d1 */

    /* d2 = |p[i+2] - p[i-2]| */
    movsd %xmm5, %xmm2         /* reuse xmm2 for p[i+2] */
    subsd %xmm1, %xmm2
    andpd %xmm15, %xmm2        /* xmm2 = d2 */

    /* denom = max(d2, 1e-99) */
    maxsd %xmm9, %xmm2         /* xmm2 = denom */

    /* z = d1 / (gamma[i] * p[i]) */
    mulsd %xmm3, %xmm8         /* xmm8 = gamma[i] * p[i] */
    movsd %xmm0, %xmm1         /* xmm1 = d1 */
    divsd %xmm8, %xmm1         /* xmm1 = z */

    /* b = d1 / denom */
    divsd %xmm2, %xmm0         /* xmm0 = b */

    /* a = (0.85 - b) / 0.10 */
    movsd %xmm10, %xmm2        /* xmm2 = 0.85 */
    subsd %xmm0, %xmm2
    divsd %xmm11, %xmm2        /* xmm2 = a */

    /* clamp a to [0, 1] */
    xorpd %xmm3, %xmm3         /* xmm3 = 0.0 */
    maxsd %xmm3, %xmm2
    minsd %xmm14, %xmm2        /* xmm2 = a clamped */

    /* f = 1.0 initially; update if u[i+1] < u[i] */
    ucomisd %xmm6, %xmm7       /* compare u[i+1] (xmm7) and u[i] (xmm6) */
    jb .Lif_body               /* jump if u[i+1] < u[i] */

    /* else: f = 1.0 */
    movsd %xmm14, %xmm0
    jmp .Lendif

.Lif_body:
    /* if-body: u[i+1] < u[i] */
    movsd %xmm12, %xmm0        /* xmm0 = 0.75 */
    subsd %xmm1, %xmm0         /* xmm0 = 0.75 - z */
    divsd %xmm13, %xmm0        /* xmm0 = (0.75 - z) / 0.50 */
    minsd %xmm14, %xmm0        /* xmm0 = min(1, ...) */
    maxsd %xmm2, %xmm0         /* xmm0 = max(a, ...) = f */

.Lendif:
    /* flat[i] = min(1, f) */
    minsd %xmm14, %xmm0
    movsd %xmm0, (%rdx)

    /* Advance to next cell */
    addq $56, %rsi             /* q_i += 56 bytes (7 doubles) */
    addq $8, %rdx              /* flat_i += 8 bytes */
    decq %rdi
    jnz .Lloop

.Lend:
    ret

.size ni_flattening, .-ni_flattening
