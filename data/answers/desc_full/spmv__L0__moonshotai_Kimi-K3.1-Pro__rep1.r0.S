.text
.globl spmv
.type spmv, @function
spmv:
    # Load the seventh argument, y, from the stack.
    movq    8(%rsp), %r10

    testq   %rdi, %rdi
    jle     .Lreturn

    # rdi = number of rows remaining
    # rdx = pointer to rowptr[i]
    # r10 = pointer to y[i]
    # rsi is available as a temporary since ncols is not needed.

.p2align 4
.Lrow:
    movq    (%rdx), %rax          # k = rowptr[i]
    movq    8(%rdx), %r11         # end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0          # s = 0.0

    cmpq    %r11, %rax
    jge     .Lstore               # Empty row

.p2align 4
.Linner:
    movq    (%rcx,%rax,8), %rsi   # Column index col[k]
    movsd   (%r8,%rax,8), %xmm1   # val[k]
    mulsd   (%r9,%rsi,8), %xmm1   # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0          # s += product

    incq    %rax
    cmpq    %r11, %rax
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10)         # y[i] = s
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow

.Lreturn:
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
