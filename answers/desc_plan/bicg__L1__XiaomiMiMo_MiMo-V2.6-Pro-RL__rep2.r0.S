        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r12              /* r12 = m (columns / row length) */
        movq    %rsi, %r13              /* r13 = n (rows)                 */
        movq    %rcx, %r14              /* r14 = s (base, constant)       */
        movq    32(%rsp), %rax          /* rax = r, 7th arg at rsp+8,
                                           rsp moved down 24 by the pushes */

        vpxor   %ymm0, %ymm0, %ymm0     /* +0.0 in all four lanes         */

        /* ---------------------------------------------------------- */
        /* pass 0:  s[0 .. m-1] = 0.0                                  */
        /* ---------------------------------------------------------- */
        xorl    %r11d, %r11d            /* j = 0                        */
        .p2align 4
.Lzero_vec:
        leaq    4(%r11), %r10           /* bound test: j+4 <= m         */
        cmpq    %r12, %r10
        ja      .Lzero_tail
        vmovupd %ymm0, (%r14,%r11,8)
        addq    $4, %r11
        jmp     .Lzero_vec

        .p2align 4
.Lzero_tail:
        cmpq    %r12, %r11
        jae     .Lzero_done
        vmovsd  %xmm0, (%r14,%r11,8)
        addq    $1, %r11
        jmp     .Lzero_tail
.Lzero_done:

        /* ---------------------------------------------------------- */
        /* outer loop over rows i = 0 .. n-1 (countdown in r13)        */
        /*   rdx : A row pointer      (+8*m per row)                   */
        /*   r8  : q pointer          (+8 per row)                     */
        /*   rax : r pointer          (+8 per row)                     */
        /*   r9  : p base             r14 : s base                     */
        /* ---------------------------------------------------------- */
        .p2align 4
.Lrow:
        vbroadcastsd (%rax), %ymm4      /* ymm4 = r[i] replicated 4x   */
        addq    $8, %rax

        vpxor   %ymm5, %ymm5, %ymm5     /* q sum accumulators          */
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7     /* scalar tail accumulator     */
        xorl    %r11d, %r11d            /* j = 0                       */

        /* --- vector loop, 2 x 4 elements (both sums use one A read) --- */
        .p2align 4
.Lrow_vec2:
        leaq    8(%r11), %r10           /* bound test: j+8 <= m        */
        cmpq    %r12, %r10
        ja      .Lrow_vec1

        vmovupd (%rdx,%r11,8), %ymm0    /* A[i][j .. j+3]              */
        vmovupd (%r9,%r11,8), %ymm1     /* p[j .. j+3]                 */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        vmovupd 32(%rdx,%r11,8), %ymm3  /* A[i][j+4 .. j+7]            */
        vmovupd 32(%r9,%r11,8), %ymm1   /* p[j+4 .. j+7]               */
        vmulpd  %ymm1, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6

        vmulpd  %ymm4, %ymm0, %ymm2     /* r[i] * A chunk 0            */
        vaddpd  (%r14,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%r11,8)

        vmulpd  %ymm4, %ymm3, %ymm2     /* r[i] * A chunk 1            */
        vaddpd  32(%r14,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, 32(%r14,%r11,8)

        addq    $8, %r11
        jmp     .Lrow_vec2

        /* --- vector loop, 4 elements --- */
        .p2align 4
.Lrow_vec1:
        leaq    4(%r11), %r10           /* bound test: j+4 <= m        */
        cmpq    %r12, %r10
        ja      .Lrow_scalar

        vmovupd (%rdx,%r11,8), %ymm0    /* A[i][j .. j+3]              */
        vmovupd (%r9,%r11,8), %ymm1     /* p[j .. j+3]                 */
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        vmulpd  %ymm4, %ymm0, %ymm2     /* r[i] * A[i][j .. j+3]       */
        vaddpd  (%r14,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%r11,8)

        addq    $4, %r11
        jmp     .Lrow_vec1

        /* --- scalar tail: j = m % 4 leftovers --- */
        .p2align 4
.Lrow_scalar:
        cmpq    %r12, %r11
        jae     .Lrow_reduce

        vmovsd  (%rdx,%r11,8), %xmm0    /* A[i][j]                     */
        vmovsd  (%r9,%r11,8), %xmm1     /* p[j]                        */
        vmulsd  %xmm1, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7

        vmulsd  %xmm4, %xmm0, %xmm2     /* r[i] * A[i][j]              */
        vaddsd  (%r14,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%r11,8)

        addq    $1, %r11
        jmp     .Lrow_scalar

        /* --- horizontal reduction, store q[i] --- */
.Lrow_reduce:
        vaddpd        %ymm6, %ymm5, %ymm5       /* merge the 2 accumulators */
        vextractf128  $1, %ymm5, %xmm6
        vaddpd        %xmm6, %xmm5, %xmm5       /* [b0+b2, b1+b3]           */
        vhaddpd       %xmm5, %xmm5, %xmm5       /* full vector sum in lanes */
        vaddsd        %xmm7, %xmm5, %xmm5       /* add the scalar tail sum  */
        vmovsd        %xmm5, (%r8)

        addq    $8, %r8
        leaq    (%rdx,%r12,8), %rdx     /* next row of A: + 8*m bytes  */
        decq    %r13
        jnz     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
