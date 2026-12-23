/* ni_flattening: x86-64 System V, GNU as (AT&T syntax)
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 * Scalar SSE2 implementation. Cell k (-2 <= k <= n+1) starts at
 * q + 7*(k+2) doubles, i.e. 56 bytes per cell. Within a cell:
 *   density +0, u +8, v +16, w +24, pressure +32, gamma +40, energy +48
 * The loop keeps r8 pointing at the base of cell i, so the neighbours
 * of cell i are at fixed displacements of +/-56 and +/-112 bytes.
 * No calls, no stack use, no FMA: every operation is IEEE double.
 */

    .section .rodata
    .p2align 4
.Labs:                              /* 16-byte mask clearing sign bits */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
.Ltiny:
    .double 1e-99
.L085:
    .double 0.85
.L010:
    .double 0.10
.L075:
    .double 0.75
.L050:
    .double 0.50
.L1:
    .double 1.0
.L0:
    .double 0.0

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    112(%rsi), %r8          /* r8 = &cell(0) = q + 7*2 doubles */
    xorl    %ecx, %ecx              /* rcx = i */

.Lloop:
    /* d1 = |p[i+1] - p[i-1]| */
    movsd   88(%r8), %xmm0          /* p[i+1] */
    subsd   -24(%r8), %xmm0         /* - p[i-1] */
    andpd   .Labs(%rip), %xmm0      /* xmm0 = d1 */

    /* d2 = |p[i+2] - p[i-2]| ; d2c = max(d2, 1e-99) */
    movsd   144(%r8), %xmm1         /* p[i+2] */
    subsd   -80(%r8), %xmm1         /* - p[i-2] */
    andpd   .Labs(%rip), %xmm1      /* xmm1 = d2 */
    maxsd   .Ltiny(%rip), %xmm1     /* xmm1 = d2c */

    /* b = d1 / d2c */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* xmm2 = b */

    /* z = d1 / (gamma[i] * p[i]) */
    movsd   40(%r8), %xmm3          /* gamma[i] */
    mulsd   32(%r8), %xmm3          /* * p[i] */
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            /* xmm4 = z */

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   .L085(%rip), %xmm5
    subsd   %xmm2, %xmm5            /* 0.85 - b */
    divsd   .L010(%rip), %xmm5      /* / 0.10 */
    minsd   .L1(%rip), %xmm5        /* min(1, .) */
    maxsd   .L0(%rip), %xmm5        /* max(0, .) -> xmm5 = a */

    /* if (u[i+1] < u[i]) -- ordered compare; NaN takes the "else" path */
    movsd   8(%r8), %xmm6           /* u[i] */
    comisd  64(%r8), %xmm6          /* compare u[i] with u[i+1] */
    jbe     .Lnof                   /* not (u[i] > u[i+1]) */

    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd   .L075(%rip), %xmm6
    subsd   %xmm4, %xmm6            /* 0.75 - z */
    divsd   .L050(%rip), %xmm6      /* / 0.50 */
    minsd   .L1(%rip), %xmm6        /* min(1, .) */
    maxsd   %xmm5, %xmm6            /* max(a, .) -> f */
    minsd   .L1(%rip), %xmm6        /* min(1, f) */
    jmp     .Lst

.Lnof:
    movsd   .L1(%rip), %xmm6        /* f = 1 -> flat = 1 */

.Lst:
    movsd   %xmm6, (%rdx,%rcx,8)    /* flat[i] = result */
    addq    $56, %r8                /* advance to cell i+1 */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Lret:
    ret
    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack,"",@progbits
