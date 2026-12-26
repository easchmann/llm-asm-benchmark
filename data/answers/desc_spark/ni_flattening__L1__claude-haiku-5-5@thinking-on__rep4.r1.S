/* ni_flattening: x86-64 GNU as, AT&T syntax, System V ABI.
 *   rdi = n, rsi = q, rdx = flat
 * Cell i base = q + 56*(i+2). Within a cell: density @0, u @8, p @32, gamma @40.
 * Scalar SSE2 only; no stack use, no calls. */

    .text
    .globl ni_flattening
    .type  ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %ecx, %ecx              /* i = 0 */
    leaq    112(%rsi), %r8          /* r8 = &cell(i) = q + 56*(i+2) */

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd   88(%r8), %xmm0          /* p[i+1] */
    subsd   -24(%r8), %xmm0         /* p[i+1] - p[i-1] */
    andpd   absmask(%rip), %xmm0    /* xmm0 = d1 */

    /* d2c = max(|p[i+2] - p[i-2]|, 1e-99) */
    movsd   144(%r8), %xmm1         /* p[i+2] */
    subsd   -80(%r8), %xmm1         /* p[i+2] - p[i-2] */
    andpd   absmask(%rip), %xmm1    /* |d2| */
    maxsd   eps(%rip), %xmm1        /* xmm1 = d2c */

    /* b = d1 / d2c */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* xmm2 = b */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   c085(%rip), %xmm3
    subsd   %xmm2, %xmm3            /* 0.85 - b */
    divsd   c010(%rip), %xmm3       /* / 0.10 */
    minsd   c1(%rip), %xmm3         /* min(., 1) */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3            /* max(., 0): xmm3 = a */

    /* if u[i+1] < u[i] then f = max(a, min(1, (0.75 - z)/0.50)) else f = 1 */
    movsd   8(%r8), %xmm5           /* u[i] */
    ucomisd 64(%r8), %xmm5          /* flags from u[i] vs u[i+1] */
    jbe     .Lone                   /* not (u[i] > u[i+1]) -> f = 1 */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   40(%r8), %xmm6          /* gamma */
    mulsd   32(%r8), %xmm6          /* gamma * p[i] */
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7            /* xmm7 = z */

    /* g = min(1, (0.75 - z) / 0.50) */
    movsd   c075(%rip), %xmm6
    subsd   %xmm7, %xmm6            /* 0.75 - z */
    divsd   c050(%rip), %xmm6       /* / 0.50 */
    minsd   c1(%rip), %xmm6         /* min(., 1) */

    /* f = max(a, g) */
    maxsd   %xmm6, %xmm3
    jmp     .Lstore

.Lone:
    movsd   c1(%rip), %xmm3         /* f = 1 */

.Lstore:
    minsd   c1(%rip), %xmm3         /* f = min(1, f) */
    movsd   %xmm3, (%rdx,%rcx,8)    /* flat[i] = f */

    addq    $56, %r8                /* next cell */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
eps:
    .double 1e-99
c085:
    .double 0.85
c010:
    .double 0.10
c075:
    .double 0.75
c050:
    .double 0.50
c1:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
