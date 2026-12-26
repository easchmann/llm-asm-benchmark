/*
 * ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64:  rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -2 .. n+1, field v of cell c at
 *   q[7*(c+2)+v] :  0 density, 1 u_x, 2 u_y, 3 u_z, 4 pressure, 5 gamma, 6 Uint
 * flat[i] is the flattening factor of cell i.
 *
 * Per cell i (0 <= i < n):
 *   d1 = |p[i+1]-p[i-1]|;  d2 = |p[i+2]-p[i-2]|
 *   b  = d1 / max(d2, 1e-99)
 *   z  = d1 / (gamma[i]*p[i])
 *   a  = max(0, min(1, (0.85-b)/0.10))
 *   f  = 1 ; if (u[i+1] < u[i]) f = max(a, min(1, (0.75-z)/0.50))
 *   flat[i] = min(1, f)
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi              /* n >= 1 is guaranteed, but stay safe */
        jle     .Ldone

        /* %rsi = &p[i] = q + 56*(i+2) + 32 ; advanced by 56 each iteration */
        addq    $144, %rsi

        movapd  .Labs_mask(%rip), %xmm5 /* clear the sign bit */
        movsd   .Lone(%rip), %xmm6      /* 1.0 */
        pxor    %xmm7, %xmm7            /* +0.0 */

        .p2align 4
.Lloop:
        /* ---- d1 = |p[i+1] - p[i-1]| ---- */
        movsd   -56(%rsi), %xmm0        /* p[i-1] */
        movsd   56(%rsi), %xmm1         /* p[i+1] */
        subsd   %xmm0, %xmm1
        andpd   %xmm5, %xmm1            /* xmm1 = d1 */

        /* ---- d2 = |p[i+2] - p[i-2]| ---- */
        movsd   -112(%rsi), %xmm2       /* p[i-2] */
        movsd   112(%rsi), %xmm3        /* p[i+2] */
        subsd   %xmm2, %xmm3
        andpd   %xmm5, %xmm3            /* xmm3 = d2 */

        /* ---- if (!(u[i+1] < u[i])) f = 1 ---- */
        movsd   -24(%rsi), %xmm0        /* u[i]   */
        movsd   32(%rsi), %xmm2         /* u[i+1] */
        comisd  %xmm2, %xmm0            /* u[i] ? u[i+1] */
        jbe     .Lno_converge           /* u[i] <= u[i+1] (or unordered) -> f = 1 */

        /* ---- z = d1 / (gamma[i] * p[i]) ---- */
        movsd   8(%rsi), %xmm0          /* gamma[i] */
        mulsd   (%rsi), %xmm0           /* gamma[i] * p[i] */
        movsd   %xmm1, %xmm2
        divsd   %xmm0, %xmm2            /* xmm2 = z */

        /* ---- b = d1 / max(d2, 1e-99) ---- */
        movsd   .Ltiny(%rip), %xmm0
        maxsd   %xmm3, %xmm0            /* max(d2, 1e-99) */
        divsd   %xmm0, %xmm1            /* xmm1 = b */

        /* ---- a = max(0, min(1, (0.85 - b) / 0.10)) ---- */
        movsd   .Lc085(%rip), %xmm0
        subsd   %xmm1, %xmm0            /* 0.85 - b */
        divsd   .Lc010(%rip), %xmm0     /* / 0.10 */
        minsd   %xmm6, %xmm0
        maxsd   %xmm7, %xmm0            /* xmm0 = a */

        /* ---- f = max(a, min(1, (0.75 - z) / 0.50)) ---- */
        movsd   .Lc075(%rip), %xmm1
        subsd   %xmm2, %xmm1            /* 0.75 - z */
        divsd   .Lc050(%rip), %xmm1     /* / 0.50 */
        minsd   %xmm6, %xmm1
        maxsd   %xmm0, %xmm1            /* xmm1 = f */

        minsd   %xmm6, %xmm1            /* flat[i] = min(1, f) */
        movsd   %xmm1, (%rdx)
        jmp     .Ladvance

.Lno_converge:
        movsd   %xmm6, (%rdx)           /* f = 1 */

.Ladvance:
        addq    $56, %rsi               /* next cell state */
        addq    $8, %rdx                /* next flat element */
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 16
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Ltiny: .double 1e-99
.Lc085: .double 0.85
.Lc010: .double 0.10
.Lc075: .double 0.75
.Lc050: .double 0.50
.Lone:  .double 1.0

        .section .note.GNU-stack,"",@progbits
