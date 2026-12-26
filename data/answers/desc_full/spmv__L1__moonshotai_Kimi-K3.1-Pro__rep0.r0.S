    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y

    movq    8(%rsp), %r10          # y
    pushq   %rbx                   # Preserve callee-saved register
    xorl    %esi, %esi             # i = 0

.Lrow_loop:
    cmpq    %rdi, %rsi
    jge     .Ldone

    movq    (%rdx,%rsi,8), %rax    # k = rowptr[i]
    movq    8(%rdx,%rsi,8), %r11   # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # sum = 0.0

.Lnonzero_loop:
    cmpq    %r11, %rax
    jge     .Lstore_row

    movq    (%rcx,%rax,8), %rbx    # column index
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    mulsd   (%r9,%rbx,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # sum += product

    incq    %rax
    jmp     .Lnonzero_loop

.Lstore_row:
    movsd   %xmm0, (%r10,%rsi,8)   # y[i] = sum
    incq    %rsi
    jmp     .Lrow_loop

.Ldone:
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
