    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    # Load the seventh argument, y, without modifying the stack.
    movq    8(%rsp), %r10

    testq   %rdi, %rdi
    jle     .Lspmv_done

.Lspmv_row:
    movq    (%rdx), %rax          # rax = k = rowptr[i]
    movq    8(%rdx), %rsi         # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0   # row sum = 0.0

    cmpq    %rsi, %rax
    jge     .Lspmv_store          # Also handles empty rows.

.Lspmv_nonzero:
    movq    (%rcx,%rax,8), %r11   # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1   # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # sum += val[k] * x[col[k]]

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lspmv_nonzero

.Lspmv_store:
    vmovsd  %xmm0, (%r10)         # y[i] = sum
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lspmv_row

.Lspmv_done:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
