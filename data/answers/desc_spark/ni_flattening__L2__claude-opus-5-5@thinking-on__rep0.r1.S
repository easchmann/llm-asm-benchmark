/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 * Cell i starts at q + 56*(i+2). Offsets: u = +8, p = +32, gamma = +40.
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        addq    $112, %rsi              /* rsi -> cell 0 */

        movsd   .Labsmask(%rip), %xmm8  /* abs mask (low lane suffices) */
        movsd   .Leta(%rip), %xmm9      /* eta = 1e-99 */
        movsd   .Lc085(%rip), %xmm10    /* 0.85 */
        movapd  %xmm10, %xmm11
        subsd   .Lc075(%rip), %xmm11    /* 0.85 - 0.75 */
        movsd   .Lone(%rip), %xmm12     /* 1.0 */
        xorpd   %xmm13, %xmm13          /* 0.0 */
        movsd   .Lc075(%rip), %xmm14    /* 0.75 */
        movsd   .Lc075(%rip), %xmm15
        subsd   .Lc025(%rip), %xmm15    /* 0.75 - 0.25 */

        xorl    %ecx, %ecx
.Lloop:
        /* dp = |p(i+1) - p(i-1)| */
        movsd   88(%rsi), %xmm0
        subsd   -24(%rsi), %xmm0
        andpd   %xmm8, %xmm0
        /* d2 = max(eta, |p(i+2) - p(i-2)|) */
        movsd   144(%rsi), %xmm1
        subsd   -80(%rsi), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1
        /* b = dp / d2 */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movapd  %xmm10, %xmm3
        subsd   %xmm2, %xmm3
        divsd   %xmm11, %xmm3
        minsd   %xmm12, %xmm3
        maxsd   %xmm13, %xmm3
        /* Z = dp / (gamma * p) */
        movsd   40(%rsi), %xmm4
        mulsd   32(%rsi), %xmm4
        divsd   %xmm4, %xmm0
        /* f = max(a, min(1, (0.75 - Z) / (0.75 - 0.25))) */
        movapd  %xmm14, %xmm5
        subsd   %xmm0, %xmm5
        divsd   %xmm15, %xmm5
        minsd   %xmm12, %xmm5
        maxsd   %xmm3, %xmm5
        /* unless u(i+1) < u(i), f = 1 */
        movsd   64(%rsi), %xmm6
        ucomisd 8(%rsi), %xmm6
        jb      .Lstore
        movapd  %xmm12, %xmm5
.Lstore:
        movsd   %xmm5, (%rdx,%rcx,8)
        addq    $56, %rsi
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Leta:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
