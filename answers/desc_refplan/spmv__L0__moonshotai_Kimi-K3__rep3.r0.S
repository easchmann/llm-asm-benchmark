    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y (7th argument)
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    movq    (%rdx), %rax           # k = rowptr[i]
    movq    8(%rdx), %rsi          # end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0           # s = 0.0

    cmpq    %rsi, %rax
    jge     .Lstore                # empty row

.Linner:
    movq    (%rcx,%rax,8), %r11    # col[k]
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    mulsd   (%r9,%r11,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # s += ...
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10)          # y[i] = s
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jne     .Lrow

.Ldone:
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
