/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat
 *
 * q: cells -2 .. n+1, 7 doubles per cell:
 *    [rho, u, v, w, p, gamma, e]
 *    cell i, value v: q[7*(i+2)+v]
 *
 * Byte offsets from q + 56*i (start of cell i's data minus the
 * 2-guard-cell shift, i.e. pointer to q[7*i]):
 *    p[i-2] = 32    p[i-1] = 88    p[i] = 144
 *    p[i+1] = 200   p[i+2] = 256
 *    u[i]   = 120   u[i+1] = 176   gamma[i] = 152
 *
 * Uses only SSE2 scalar/packed instructions; no calls, no stack use,
 * only caller-saved registers.
 */
    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    movq    %rsi, %r8               # r8 -> q + 56*i
    movq    %rdx, %r9               # r9 -> &flat[i]
    xorl    %ecx, %ecx              # i = 0

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd   200(%r8), %xmm0         # p[i+1]
    subsd   88(%r8),  %xmm0         # p[i+1] - p[i-1]
    andpd   .LCabs(%rip), %xmm0     # d1 = fabs(...)

    /* denom = max(d2, 1e-99), d2 = |p[i+2] - p[i-2]| */
    movsd   256(%r8), %xmm1         # p[i+2]
    subsd   32(%r8),  %xmm1         # p[i+2] - p[i-2]
    andpd   .LCabs(%rip), %xmm1     # d2 = fabs(...)
    maxsd   .LCtiny(%rip), %xmm1    # max(d2, 1e-99)

    /* b = d1 / max(d2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   152(%r8), %xmm3         # gamma[i]
    mulsd   144(%r8), %xmm3         # gamma[i] * p[i]
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    movsd   .LC085(%rip), %xmm5
    subsd   %xmm2, %xmm5            # 0.85 - b
    divsd   .LC010(%rip), %xmm5     # / 0.10
    minsd   .LCone(%rip), %xmm5     # min(1, ...)
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm5            # a = max(0, ...)

    /* f2 = max(a, min(1, (0.75 - z)/0.50)) */
    movsd   .LC075(%rip), %xmm6
    subsd   %xmm4, %xmm6            # 0.75 - z
    divsd   .LC050(%rip), %xmm6     # / 0.50
    minsd   .LCone(%rip), %xmm6     # min(1, ...)
    maxsd   %xmm5, %xmm6            # f2 = max(a, ...)

    /* if (u[i+1] < u[i]) f = f2; else f = 1 */
    movsd   120(%r8), %xmm0         # u[i]
    ucomisd 176(%r8), %xmm0         # u[i] : u[i+1]
    ja      .Lshock                 # u[i] > u[i+1]  <=>  u[i+1] < u[i]
    movsd   .LCone(%rip), %xmm6     # f = 1
.Lshock:
    minsd   .LCone(%rip), %xmm6     # flat[i] = min(1, f)
    movsd   %xmm6, (%r9)

    addq    $56, %r8                # next cell (7 doubles)
    addq    $8,  %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.LCabs:                             # absolute-value mask (both lanes)
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .p2align 3
.LCtiny:
    .double 1e-99
.LC085:
    .double 0.85
.LC010:
    .double 0.1
.LC075:
    .double 0.75
.LC050:
    .double 0.5
.LCone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
