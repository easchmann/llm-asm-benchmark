.globl spmv
.type spmv, @function
spmv:
    # Load 7th argument (y) from stack
    movq    8(%rsp), %r10          # y pointer
    # Keep rowptr in a register for sequential access
    movq    %rdx, %r11             # current rowptr pointer
    # %rdi = nrows (used as loop counter)
    testq   %rdi, %rdi
    jz      .Ldone

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r11), %rax           # start index (rowptr[i])
    movq    8(%r11), %rsi          # end index   (rowptr[i+1])
    addq    $8, %r11               # advance rowptr pointer for next row

    xorpd   %xmm0, %xmm0           # accumulator s = 0.0

    cmpq    %rax, %rsi
    je      .Lstore                # empty row

.Linner_loop:
    # k = %rax
    movq    (%rcx, %rax, 8), %rdx      # col[k] (column index)
    movsd   (%r8, %rax, 8), %xmm1      # val[k]
    movsd   (%r9, %rdx, 8), %xmm2      # x[col[k]]
    mulsd   %xmm2, %xmm1               # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0               # s += ...
    incq    %rax
    cmpq    %rax, %rsi
    jne     .Linner_loop

.Lstore:
    movsd   %xmm0, (%r10)          # y[i] = s
    addq    $8, %r10               # advance y pointer
    decq    %rdi                   # decrement row counter
    jnz     .Lrow_loop

.Ldone:
    ret

.size spmv, .-spmv
