    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10           # y

    testq   %rdi, %rdi
    jle     .Lspmv_return

.Lspmv_row_loop:
    movq    (%rdx), %rax            # k = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

    cmpq    %rsi, %rax
    jge     .Lspmv_store_row        # empty row

.Lspmv_nonzero_loop:
    movq    (%rcx,%rax,8), %r11     # col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += val[k] * x[col[k]]

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lspmv_nonzero_loop

.Lspmv_store_row:
    vmovsd  %xmm0, (%r10)           # y[i] = sum
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jne     .Lspmv_row_loop

.Lspmv_return:
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
