/* histogram(n, data, nbins, hist)
 * x86-64 GNU assembler, AT&T syntax, System V ABI.
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 * data values are guaranteed to lie in [0, nbins-1]
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:

        /* ---------- 1. zero hist[0 .. nbins-1] ---------- */

        vpxor   %ymm0, %ymm0, %ymm0        /* 256-bit zero vector */
        movq    %rcx, %rax                 /* rax = write pointer */

.Lzero_big:                                /* 16 hist entries per pass */
        cmpq    $16, %rdx
        jb      .Lzero_tail
        vmovdqu %ymm0,   (%rax)
        vmovdqu %ymm0, 32(%rax)
        vmovdqu %ymm0, 64(%rax)
        vmovdqu %ymm0, 96(%rax)
        addq    $128, %rax
        subq    $16, %rdx
        jmp     .Lzero_big

.Lzero_tail:                               /* 0 <= rdx < 16  (^10 -> nbins % 16) */
        cmpq    $8, %rdx
        jb      .Lzero_t4
        vmovdqu %ymm0,   (%rax)
        vmovdqu %ymm0, 32(%rax)
        addq    $64, %rax
        subq    $8, %rdx
.Lzero_t4:
        cmpq    $4, %rdx
        jb      .Lzero_t2
        vmovdqu %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rdx
.Lzero_t2:
        cmpq    $2, %rdx
        jb      .Lzero_t1
        vmovdqu %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rdx
.Lzero_t1:
        cmpq    $1, %rdx
        jb      .Lzero_done
        movq    $0, (%rax)
.Lzero_done:

        /* ---------- 2. count data[0 .. n-1] ---------- */

        cmpq    $16, %rdi
        jb      .Ltail
        .p2align 4
.Lloop16:
        movq     (%rsi), %rax
        movq     8(%rsi), %rdx
        movq    16(%rsi), %r8
        movq    24(%rsi), %r9
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rdx
        movq    48(%rsi), %r8
        movq    56(%rsi), %r9
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)

        movq    64(%rsi), %rax
        movq    72(%rsi), %rdx
        movq    80(%rsi), %r8
        movq    88(%rsi), %r9
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)

        movq    96(%rsi), %rax
        movq   104(%rsi), %rdx
        movq   112(%rsi), %r8
        movq   120(%rsi), %r9
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)

        addq    $128, %rsi
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .Lloop16

.Ltail:                                    /* 0 <= rdi <= 15 */
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail4:
        cmpq    $4, %rdi
        jb      .Ltail1
        movq     (%rsi), %rax
        movq     8(%rsi), %rdx
        movq    16(%rsi), %r8
        movq    24(%rsi), %r9
        incq    (%rcx,%rax,8)
        incq    (%rcx,%rdx,8)
        incq    (%rcx,%r8,8)
        incq    (%rcx,%r9,8)
        addq    $32, %rsi
        subq    $4, %rdi
        jmp     .Ltail4
.Ltail1:
        testq   %rdi, %rdi
        jz      .Ldone
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ltail1

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
