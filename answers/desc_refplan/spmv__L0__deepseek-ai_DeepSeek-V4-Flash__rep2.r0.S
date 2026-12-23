.globl spmv
spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # seventh argument y is at 8(%rsp)
    movq 8(%rsp), %r10          # r10 = y pointer

    xorps %xmm0, %xmm0          # not strictly needed, but ensures sum register is zeroed

.Lrow_loop:
    testq %rdi, %rdi
    jz .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    movq (%rdx), %rax           # k = rowptr[i]
    movq 8(%rdx), %rsi          # end = rowptr[i+1]

    xorpd %xmm0, %xmm0          # sum = 0.0

    cmpq %rsi, %rax
    jge .Lempty_row             # if k >= end, skip inner loop

.Linner_loop:
    movq (%rcx,%rax,8), %r11    # r11 = col[k]
    movsd (%r8,%rax,8), %xmm1   # xmm1 = val[k]
    mulsd (%r9,%r11,8), %xmm1   # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0          # sum += xmm1

    incq %rax                   # k++
    cmpq %rsi, %rax
    jl .Linner_loop

.Lempty_row:
    movsd %xmm0, (%r10)         # y[i] = sum
    addq $8, %rdx               # rowptr++
    addq $8, %r10               # y++
    decq %rdi
    jmp .Lrow_loop

.Ldone:
    ret
