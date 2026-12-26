    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10         # r10 = y (shifted by push)
    xorl    %ebx, %ebx             # rbx = i = 0
    movq    (%rdx), %rax           # rax = k = rowptr[0]
.Lrow:
    cmpq    %rdi, %rbx
    jge     .Ldone
    movq    8(%rdx,%rbx,8), %r11   # r11 = end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # sum = 0
.Linner:
    cmpq    %r11, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rsi    # rsi = col[k] (ncols unused)
    movsd   (%r8,%rax,8), %xmm1    # xmm1 = val[k]
    mulsd   (%r9,%rsi,8), %xmm1    # * x[col[k]]
    addsd   %xmm1, %xmm0           # sum += ...
    incq    %rax
    jmp     .Linner
.Lstore:
    movsd   %xmm0, (%r10,%rbx,8)   # y[i] = sum
    incq    %rbx
    jmp     .Lrow
.Ldone:
    popq    %rbx
    ret
