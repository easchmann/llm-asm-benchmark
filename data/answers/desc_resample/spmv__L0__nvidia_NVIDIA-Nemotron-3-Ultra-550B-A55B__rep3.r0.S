.text
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into registers (System V AMD64 ABI)
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # 7th argument y is on stack at 8(%rsp) before pushes, but after 6 pushes it's at 56(%rsp)
    movq    56(%rsp), %r10        # y pointer

    xorq    %rbx, %rbx            # i = 0

.row_loop:
    cmpq    %rdi, %rbx
    jge     .done                 # if i >= nrows, exit

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx,%rbx,8), %r11   # start = rowptr[i]
    movq    8(%rdx,%rbx,8), %rbp  # end = rowptr[i+1]

    cmpq    %rbp, %r11
    jge     .row_empty            # if start >= end, row is empty

    # Initialize four accumulators to zero
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Compute number of 4-element chunks
    movq    %rbp, %rsi
    subq    %r11, %rsi            # rsi = length
    movq    %rsi, %rax
    shrq    $2, %rax              # rax = length / 4
    testq   %rax, %rax
    jz      .remainder

.vec_loop:
    # Load 4 column indices
    movq    (%rcx,%r11,8), %r12
    movq    8(%rcx,%r11,8), %r13
    movq    16(%rcx,%r11,8), %r14
    movq    24(%rcx,%r11,8), %r15

    # Load 4 x values (gather via scalar loads)
    movsd   (%r9,%r12,8), %xmm4
    movsd   (%r9,%r13,8), %xmm5
    movsd   (%r9,%r14,8), %xmm6
    movsd   (%r9,%r15,8), %xmm7

    # Multiply by 4 val values
    mulsd   (%r8,%r11,8), %xmm4
    mulsd   8(%r8,%r11,8), %xmm5
    mulsd   16(%r8,%r11,8), %xmm6
    mulsd   24(%r8,%r11,8), %xmm7

    # Accumulate
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    addq    $4, %r11
    decq    %rax
    jnz     .vec_loop

.remainder:
    # Handle remaining 0-3 elements
    andq    $3, %rsi
    jz      .store_sum

.rem_loop:
    movq    (%rcx,%r11,8), %rax
    movsd   (%r9,%rax,8), %xmm4
    mulsd   (%r8,%r11,8), %xmm4
    addsd   %xmm4, %xmm0
    incq    %r11
    decq    %rsi
    jnz     .rem_loop

.store_sum:
    # Reduce four accumulators
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r10,%rbx,8)  # y[i] = sum
    jmp     .row_next

.row_empty:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rbx,8)  # y[i] = 0.0

.row_next:
    incq    %rbx
    jmp     .row_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
