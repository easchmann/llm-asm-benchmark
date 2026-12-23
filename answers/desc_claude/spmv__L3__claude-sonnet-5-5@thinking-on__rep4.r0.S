    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10         # y (after push, 8(%rsp)+8)
    xorq    %r11, %r11             # i = 0
    movq    (%rdx), %rax           # k = rowptr[0]
.Lrow:
    cmpq    %rdi, %r11
    jge     .Ldone
    movq    8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Lstore
.Lnz:
    movq    (%rcx,%rax,8), %rbx    # col[k]
    movsd   (%r9,%rbx,8), %xmm1    # x[col[k]]
    mulsd   (%r8,%rax,8), %xmm1    # * val[k]
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnz
.Lstore:
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
