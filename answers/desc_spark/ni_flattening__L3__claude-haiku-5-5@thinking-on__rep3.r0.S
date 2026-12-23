/* ni_flattening: x86-64 System V, GNU as (AT&T syntax).
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * Cell k (k = -2..n+1) starts at q + 56*(k+2) bytes (7 doubles per cell).
 * Field offsets within a cell: density 0, vx 8, vy 16, vz 24,
 * pressure 32, gamma 40, energy 48.
 *
 * rax walks the cell pointer for cell i, starting at q + 112 (cell 0)
 * and advancing 56 bytes per iteration. Neighbours are at fixed
 * offsets from rax:
 *   cell i-2 -> rax-112, cell i-1 -> rax-56,
 *   cell i+1 -> rax+56,  cell i+2 -> rax+112.
 */

        .section .rodata
        .align 16
.LCabsmask:
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
.LCc085:
        .double 0.85
.LCc010:
        .double 0.10
.LCc075:
        .double 0.75
.LCc050:
        .double 0.50
.LCone:
        .double 1.0
.LCtiny:
        .double 1e-99

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %ecx, %ecx              /* i = 0 */
        leaq    112(%rsi), %rax         /* &cell(i) = q + 56*(i+2) */

.Lloop:
        /* d = |p(i+1) - p(i-1)| */
        movsd   88(%rax), %xmm0         /* p(i+1) */
        subsd   -24(%rax), %xmm0        /* - p(i-1) */
        andpd   .LCabsmask(%rip), %xmm0 /* xmm0 = d */

        /* e = max(|p(i+2) - p(i-2)|, 1e-99) */
        movsd   144(%rax), %xmm1        /* p(i+2) */
        subsd   -80(%rax), %xmm1        /* - p(i-2) */
        andpd   .LCabsmask(%rip), %xmm1
        maxsd   .LCtiny(%rip), %xmm1    /* xmm1 = e' */

        /* b = d / e' */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* xmm2 = b */

        /* z = d / (gamma_i * p_i) */
        movsd   40(%rax), %xmm3         /* gamma_i */
        mulsd   32(%rax), %xmm3         /* * p_i */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            /* xmm4 = z */

        /* if vx(i+1) < vx(i) compute, else flat = 1
           ucomisd compares vx(i) with vx(i+1); jbe catches
           vx(i) <= vx(i+1) and unordered (NaN) */
        movsd   8(%rax), %xmm5          /* vx(i) */
        ucomisd 64(%rax), %xmm5         /* vs vx(i+1) */
        jbe     .Lone

        /* a = clamp((0.85 - b) / 0.10, 0, 1) */
        movsd   .LCc085(%rip), %xmm6
        subsd   %xmm2, %xmm6
        divsd   .LCc010(%rip), %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm6            /* max(a, 0) */
        minsd   .LCone(%rip), %xmm6     /* min(a, 1) */

        /* c = min((0.75 - z) / 0.50, 1) */
        movsd   .LCc075(%rip), %xmm8
        subsd   %xmm4, %xmm8
        divsd   .LCc050(%rip), %xmm8
        minsd   .LCone(%rip), %xmm8

        /* flat = min(max(a, c), 1) */
        maxsd   %xmm8, %xmm6
        minsd   .LCone(%rip), %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)
        jmp     .Lnext

.Lone:
        movsd   .LCone(%rip), %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)

.Lnext:
        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop

.Ldone:
        ret

        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
