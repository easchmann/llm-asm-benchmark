    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows, rsi = ncols (unused), rdx = rowptr
    #   rcx = col, r8 = val, r9 = x, 8(%rsp) = y

    pushq   %rbx
    movq    16(%rsp), %rbx          # y (stack argument)

    xorl    %eax, %eax              # i = 0
    movq    (%rdx), %r10            # k = rowptr[0]

.Lrow_loop:
    movq    8(%rdx,%rax,8), %r11    # row_end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0            # s = 0.0

    cmpq    %r11, %r10
    jge     .Lstore_row             # also handles empty rows

    .p2align 4, 0x90
.Ldot_loop:
    movq    (%rcx,%r10,8), %rsi     # column index
    movsd   (%r8,%r10,8), %xmm1
    mulsd   (%r9,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    cmpq    %r11, %r10
    jl      .Ldot_loop

.Lstore_row:
    movsd   %xmm0, (%rbx,%rax,8)     # y[i] = s
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
