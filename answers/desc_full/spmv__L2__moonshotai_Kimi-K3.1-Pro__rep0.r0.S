    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr
    #   rcx = col, r8 = val, r9 = x, 8(%rsp) = y
    movq    8(%rsp), %r11           # y
    pushq   %rbx

    xorl    %eax, %eax              # row index i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    movq    (%rdx,%rax,8), %r10     # p = rowptr[i]
    movq    8(%rdx,%rax,8), %rbx    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %rbx, %r10
    jge     .Lstore                 # also handles empty rows

.Lnonzero_loop:
    movq    (%rcx,%r10,8), %rsi     # column index
    movsd   (%r8,%r10,8), %xmm1     # val[p]
    mulsd   (%r9,%rsi,8), %xmm1     # val[p] * x[col[p]]
    addsd   %xmm1, %xmm0            # sum += product

    incq    %r10
    cmpq    %rbx, %r10
    jl      .Lnonzero_loop

.Lstore:
    movsd   %xmm0, (%r11,%rax,8)    # y[i] = sum
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

.Ldone:
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
