# histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# GNU assembler, AT&T syntax, x86-64 Linux.

        .text
        .globl histogram
        .type histogram, @function
        .align 16
histogram:
        # ---------------------------------------------------------------
        # 1) Zero the hist[] array (its input contents are undefined).
        #    Vectorized in 4-lane (32-byte) chunks with a scalar tail.
        # ---------------------------------------------------------------
        xorl    %eax, %eax              # rax = index b (8-byte units)
        movq    %rdx, %r8
        andq    $-4, %r8                # r8 = nbins & ~3  (vector limit)
        cmpq    %r8, %rax
        jae     .Lclear_tail            # fewer than 4 bins: scalar only

        vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0
.Lclear_vec:
        vmovdqu %ymm0, (%rcx,%rax,8)    # hist[b..b+3] = 0
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .Lclear_vec
        vzeroupper

.Lclear_tail:
        cmpq    %rdx, %rax
        jae     .Lclear_done
.Lclear_tail_loop:
        movq    $0, (%rcx,%rax,8)       # hist[b] = 0
        incq    %rax
        cmpq    %rdx, %rax
        jb      .Lclear_tail_loop
.Lclear_done:

        # ---------------------------------------------------------------
        # 2) Count: for each element of data[], increment hist[value].
        #    Values are guaranteed in [0, nbins-1], so no bounds check.
        #    Main loop processes 4 elements per iteration (32 bytes),
        #    scalar tail handles the remaining n & 3 elements first.
        # ---------------------------------------------------------------
        movq    %rdi, %r8
        andq    $-4, %r8                # r8 = n & ~3   (main loop count)
        subq    %r8, %rdi               # rdi = n & 3   (tail count)

        testq   %rdi, %rdi
        jz      .Lcount_main
.Lcount_tail_loop:
        movq    (%rsi), %rax            # value = *data
        incq    (%rcx,%rax,8)           # hist[value]++
        addq    $8, %rsi                # data++
        decq    %rdi
        jnz     .Lcount_tail_loop

.Lcount_main:
        testq   %r8, %r8
        jz      .Ldone
.Lcount_loop:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    8(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    16(%rsi), %rax
        incq    (%rcx,%rax,8)
        movq    24(%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $32, %rsi               # data += 4
        subq    $4, %r8
        jnz     .Lcount_loop

.Ldone:
        ret

        .size histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
