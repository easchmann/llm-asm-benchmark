        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        # The seventh argument, y, is passed on the stack.
        movq    8(%rsp), %r10

        testq   %rdi, %rdi
        jle     .Lspmv_return

        # Initialize col and val cursors at rowptr[0].  Thereafter,
        # processing one row leaves both cursors at the next row's start.
        movq    (%rdx), %r11            # current CSR position
        leaq    (%rcx,%r11,8), %rcx     # col cursor
        leaq    (%r8,%r11,8), %r8       # val cursor
        addq    $8, %rdx                # points to rowptr[i+1]

.Lspmv_row:
        movq    (%rdx), %rsi            # rowptr[i+1]
        addq    $8, %rdx
        subq    %r11, %rsi              # number of nonzeros in this row
        addq    %rsi, %r11              # current position = rowptr[i+1]

        xorpd   %xmm0, %xmm0

        # Short rows use a single accumulator, avoiding reduction overhead.
        cmpq    $4, %rsi
        jae     .Lspmv_long_row

        testq   %rsi, %rsi
        jz      .Lspmv_row_done

        .p2align 4
.Lspmv_short_loop:
        movq    (%rcx), %rax
        movsd   (%r9,%rax,8), %xmm4
        mulsd   (%r8), %xmm4
        addsd   %xmm4, %xmm0

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rsi
        jne     .Lspmv_short_loop

.Lspmv_row_done:
        movsd   %xmm0, (%r10)
        addq    $8, %r10
        decq    %rdi
        jne     .Lspmv_row

.Lspmv_return:
        ret

        # For longer rows, use four independent accumulators to reduce
        # the floating-point addition dependency chain.
        .p2align 4
.Lspmv_long_row:
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        .p2align 4
.Lspmv_by_four:
        movq    0(%rcx), %rax
        movsd   (%r9,%rax,8), %xmm4
        mulsd   0(%r8), %xmm4
        addsd   %xmm4, %xmm0

        movq    8(%rcx), %rax
        movsd   (%r9,%rax,8), %xmm5
        mulsd   8(%r8), %xmm5
        addsd   %xmm5, %xmm1

        movq    16(%rcx), %rax
        movsd   (%r9,%rax,8), %xmm6
        mulsd   16(%r8), %xmm6
        addsd   %xmm6, %xmm2

        movq    24(%rcx), %rax
        movsd   (%r9,%rax,8), %xmm7
        mulsd   24(%r8), %xmm7
        addsd   %xmm7, %xmm3

        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lspmv_by_four

        # Handle the remaining zero to three nonzeros.
        testq   %rsi, %rsi
        jz      .Lspmv_reduce

.Lspmv_long_tail:
        movq    (%rcx), %rax
        movsd   (%r9,%rax,8), %xmm4
        mulsd   (%r8), %xmm4
        addsd   %xmm4, %xmm0

        addq    $8, %rcx
        addq    $8, %r8
        decq    %rsi
        jne     .Lspmv_long_tail

.Lspmv_reduce:
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        jmp     .Lspmv_row_done

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
