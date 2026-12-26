/* ni_flattening: x86-64 System V, GNU as (AT&T syntax)
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Cell i (-2 <= i <= n+1) starts at q + 56*(i+2) bytes:
 *   +0 density, +8 u, +16 v, +24 w, +32 pressure, +40 gamma, +48 energy
 *
 * r9 points at cell i. Neighbour cells are reached with fixed offsets:
 *   cell i+1: r9+56, cell i-1: r9-56, cell i+2: r9+112, cell i-2: r9-112
 */

        .section .rodata
        .p2align 4
absmask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_1e99:     .double 1e-99
c_0_85:     .double 0.85
c_0_10:     .double 0.10
c_0_75:     .double 0.75
c_0_50:     .double 0.50
c_1_0:      .double 1.0
c_0_0:      .double 0.0

        .text
        .globl ni_flattening
        .type  ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %rcx              /* loop counter = n */
        lea     112(%rsi), %r9          /* r9 = &cell 0 */

.Lloop:
        /* d1 = |p[i+1] - p[i-1]| */
        movsd   88(%r9), %xmm0          /* p[i+1] */
        subsd   -24(%r9), %xmm0         /* - p[i-1] */
        andpd   absmask(%rip), %xmm0    /* xmm0 = d1 */

        /* d2 = |p[i+2] - p[i-2]| */
        movsd   144(%r9), %xmm1         /* p[i+2] */
        subsd   -80(%r9), %xmm1         /* - p[i-2] */
        andpd   absmask(%rip), %xmm1
        maxsd   c_1e99(%rip), %xmm1     /* xmm1 = max(d2, 1e-99) */

        /* b = d1 / max(d2, 1e-99) */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* xmm2 = b */

        /* z = d1 / (gamma[i] * p[i]) */
        movsd   40(%r9), %xmm3          /* gamma[i] */
        mulsd   32(%r9), %xmm3          /* * p[i] */
        divsd   %xmm3, %xmm0            /* xmm0 = z */

        /* a = max(0, min(1, (0.85 - b) / 0.10)) */
        movsd   c_0_85(%rip), %xmm4
        subsd   %xmm2, %xmm4            /* 0.85 - b */
        divsd   c_0_10(%rip), %xmm4
        minsd   c_1_0(%rip), %xmm4
        maxsd   c_0_0(%rip), %xmm4      /* xmm4 = a */

        /* if (u[i+1] < u[i]) */
        movsd   8(%r9), %xmm5           /* u[i] */
        ucomisd 64(%r9), %xmm5          /* compare u[i] with u[i+1] */
        ja      .Lcomp                  /* u[i] > u[i+1] */

        movsd   c_1_0(%rip), %xmm6      /* f = 1 */
        jmp     .Lstore

.Lcomp:
        /* g = min(1, (0.75 - z) / 0.50) */
        movsd   c_0_75(%rip), %xmm6
        subsd   %xmm0, %xmm6            /* 0.75 - z */
        divsd   c_0_50(%rip), %xmm6
        minsd   c_1_0(%rip), %xmm6
        /* f = max(a, g) */
        maxsd   %xmm4, %xmm6

.Lstore:
        /* flat[i] = min(1, f) */
        minsd   c_1_0(%rip), %xmm6
        movsd   %xmm6, (%rdx)

        add     $56, %r9
        add     $8, %rdx
        dec     %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
