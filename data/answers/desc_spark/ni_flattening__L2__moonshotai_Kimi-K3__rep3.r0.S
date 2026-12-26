/* ni_flattening.S
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cell i lives at q[7*(i+2) .. 7*(i+2)+6].
 * For loop cell i, with rsi advanced by 56 bytes per iteration:
 *   p_{i-2} :  32(%rsi)      u_i     : 120(%rsi)
 *   p_{i-1} :  88(%rsi)      p_i     : 144(%rsi)
 *   gamma_i : 152(%rsi)      u_{i+1} : 176(%rsi)
 *   p_{i+1} : 200(%rsi)      p_{i+2} : 256(%rsi)
 */

        .section        .rodata
        .p2align        4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Leta:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25
.Lc1:
        .double 1.0

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        movq    %rdi, %rcx              /* loop counter = n */

        /* hoist constants */
        movapd  .Labsmask(%rip), %xmm8  /* |x| mask */
        movsd   .Leta(%rip), %xmm9      /* eta = 1e-99 */
        movsd   .Lc085(%rip), %xmm10    /* 0.85 */
        movsd   .Lc075(%rip), %xmm11    /* 0.75 */
        movsd   .Lc025(%rip), %xmm15    /* 0.25 */
        movsd   .Lc1(%rip), %xmm14      /* 1.0 */
        movapd  %xmm10, %xmm12
        subsd   %xmm11, %xmm12          /* 0.85 - 0.75 (exact double eval) */
        movapd  %xmm11, %xmm13
        subsd   %xmm15, %xmm13          /* 0.75 - 0.25 = 0.5 */
        xorpd   %xmm7, %xmm7            /* 0.0 */

.Lloop:
        /* f_i = 1 unless u_{i+1} < u_i */
        movsd   176(%rsi), %xmm6        /* u_{i+1} */
        ucomisd 120(%rsi), %xmm6        /* u_{i+1} ? u_i */
        jb      .Lflatten               /* CF=1: u_{i+1} < u_i */
        movsd   %xmm14, (%rdx)          /* flat_i = 1 */
        jmp     .Lnext

.Lflatten:
        /* Delta p = |p_{i+1} - p_{i-1}| */
        movsd   200(%rsi), %xmm0
        subsd    88(%rsi), %xmm0
        andpd   %xmm8, %xmm0            /* Dp */

        /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
        movsd   256(%rsi), %xmm1
        subsd    32(%rsi), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1

        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            /* b = Dp / denom */

        /* Z = Dp / (gamma_i * p_i) */
        movsd   152(%rsi), %xmm3        /* gamma_i */
        mulsd   144(%rsi), %xmm3        /* gamma_i * p_i */
        divsd   %xmm3, %xmm0            /* Z */

        /* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
        movapd  %xmm10, %xmm4
        subsd   %xmm2, %xmm4
        divsd   %xmm12, %xmm4
        minsd   %xmm14, %xmm4           /* min(1, .) */
        maxsd   %xmm7, %xmm4            /* max(0, .) -> a */

        /* g = min(1, (0.75 - Z)/(0.75 - 0.25)) */
        movapd  %xmm11, %xmm5
        subsd   %xmm0, %xmm5
        divsd   %xmm13, %xmm5
        minsd   %xmm14, %xmm5           /* g */

        maxsd   %xmm5, %xmm4            /* f = max(a, g) */
        movsd   %xmm4, (%rdx)           /* flat_i = f */

.Lnext:
        addq    $56, %rsi               /* next cell (7 doubles) */
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop
        ret
        .size   ni_flattening, .-ni_flattening

        .section        .note.GNU-stack,"",@progbits
