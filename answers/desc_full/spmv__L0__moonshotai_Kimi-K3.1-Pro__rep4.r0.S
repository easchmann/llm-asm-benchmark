    .text
    .globl spmv
    .type spmv, @function
spmv:
    # The seventh argument, y, is passed on the stack.
    movq    8(%rsp), %r10

    testq   %rdi, %rdi
    jle     .Lspmv_done

    # %rax holds k, initially rowptr[0].
    movq    (%rdx), %rax

    .p2align 4
.Lspmv_row:
    # %r11 = rowptr[i + 1]
    movq    8(%rdx), %r11
    xorpd   %xmm0, %xmm0          # s = 0.0

    cmpq    %r11, %rax
    jge     .Lspmv_store          # Empty row

    .p2align 4
.Lspmv_inner:
    movq    (%rcx,%rax,8), %rsi   # col[k]
    movsd   (%r8,%rax,8), %xmm1   # val[k]
    mulsd   (%r9,%rsi,8), %xmm1   # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %r11, %rax
    jl      .Lspmv_inner

.Lspmv_store:
    movq    %r11, %rax            # Next row starts at this row's end
    movsd   %xmm0, (%r10)

    addq    $8, %rdx              # Advance rowptr
    addq    $8, %r10              # Advance y
    decq    %rdi
    jne     .Lspmv_row

.Lspmv_done:
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
