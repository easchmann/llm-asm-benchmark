.text
.globl spmv
.type spmv, @function
spmv:
    movq    8(%rsp), %r10          # r10 = y
    movq    %rdi, %r11             # r11 = number of rows remaining

.Lrow_loop:
    movq    0(%rdx), %rax          # k = rowptr[i]
    movq    8(%rdx), %rsi          # end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0           # s = 0.0

    cmpq    %rsi, %rax
    jge     .Lrow_done             # Skip the inner loop if the row is empty

.Linner_loop:
    movq    (%rcx,%rax,8), %rdi    # Column index col[k]
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    mulsd   (%r9,%rdi,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # Accumulate in source order

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lrow_done:
    movsd   %xmm0, (%r10)          # y[i] = s
    addq    $8, %rdx               # Advance to the next rowptr element
    addq    $8, %r10               # Advance to the next output element
    decq    %r11
    jne     .Lrow_loop

    ret
.size spmv, .-spmv

.section .note.GNU-stack,"",@progbits
