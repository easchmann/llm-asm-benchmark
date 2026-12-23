.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack before pushing callee-saved registers
    movq    8(%rsp), %r10          # y

    pushq   %r12                   # save callee-saved r12
    .cfi_def_cfa_offset 16
    .cfi_offset r12, -16

    movq    %rdi, %r11             # nrows -> r11 (loop counter)
    xorl    %r12d, %r12d           # i = 0 (row index)

    # Registers at this point:
    # rdx = rowptr, rcx = col, r8 = val, r9 = x
    # r10 = y, r11 = nrows counter, r12 = row index i

.row_loop:
    movq    (%rdx,%r12,8), %rax            # rowptr[i]
    movq    8(%rdx,%r12,8), %rdi           # rowptr[i+1]
    subq    %rax, %rdi                     # length = end - start
    jz      .store_zero

    movq    %rax, %rsi                     # k = start
    movq    %rdi, %rax                     # count = length

    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorpd   %xmm4, %xmm4

.inner_loop:
    cmpq    $4, %rax
    jl      .remainder

    # Process 4 elements
    # Element 0
    movq    (%rcx,%rsi,8), %rdi            # col[k]
    movsd   (%r8,%rsi,8), %xmm0            # val[k]
    mulsd   (%r9,%rdi,8), %xmm0            # x[col[k]]
    addsd   %xmm0, %xmm1

    # Element 1
    movq    8(%rcx,%rsi,8), %rdi
    movsd   8(%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm2

    # Element 2
    movq    16(%rcx,%rsi,8), %rdi
    movsd   16(%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm3

    # Element 3
    movq    24(%rcx,%rsi,8), %rdi
    movsd   24(%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm4

    addq    $4, %rsi
    subq    $4, %rax
    jnz     .inner_loop

.remainder:
    testq   %rax, %rax
    jz      .sum_up

    # Element 0
    movq    (%rcx,%rsi,8), %rdi
    movsd   (%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm1
    decq    %rax
    jz      .sum_up
    addq    $1, %rsi

    # Element 1
    movq    (%rcx,%rsi,8), %rdi
    movsd   (%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm2
    decq    %rax
    jz      .sum_up
    addq    $1, %rsi

    # Element 2
    movq    (%rcx,%rsi,8), %rdi
    movsd   (%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm3
    decq    %rax
    jz      .sum_up
    addq    $1, %rsi

    # Element 3 (only reached if remainder was 4, but handled by loop above)
    movq    (%rcx,%rsi,8), %rdi
    movsd   (%r8,%rsi,8), %xmm0
    mulsd   (%r9,%rdi,8), %xmm0
    addsd   %xmm0, %xmm4

.sum_up:
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, (%r10,%r12,8)           # y[i] = sum
    jmp     .next_row

.store_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%r12,8)           # y[i] = 0.0

.next_row:
    incq    %r12
    decq    %r11
    jnz     .row_loop

    popq    %r12
    ret
