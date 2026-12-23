        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # Clear hist in four-element (32-byte) blocks.
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
        movq    %rcx, %r8

.Lzero_vector_loop:
        cmpq    $4, %rdx
        jb      .Lzero_tail_test
        vmovdqu %ymm0, (%r8)
        addq    $32, %r8
        subq    $4, %rdx
        jmp     .Lzero_vector_loop

.Lzero_tail_test:
        testq   %rdx, %rdx
        jz      .Lzero_done

.Lzero_tail_loop:
        movq    %rax, (%r8)
        addq    $8, %r8
        decq    %rdx
        jnz     .Lzero_tail_loop

.Lzero_done:
        vzeroupper

        # Accumulate one data element per iteration.
        testq   %rdi, %rdi
        jz      .Ldone

.Lhistogram_loop:
        movq    (%rsi), %rax
        incq    (%rcx,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lhistogram_loop

.Ldone:
        ret
        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
