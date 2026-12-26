.globl spmv
.type spmv, @function
spmv:
    # Load the 7th argument (y) from the stack
    movq    8(%rsp), %r10

    # Test if nrows == 0 (though problem says at least 1)
    testq   %rdi, %rdi
    jz      .Lreturn

.Lrow_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx), %rax          # k = rowptr[i]
    movq    8(%rdx), %rsi         # end = rowptr[i+1]

    # Initialize row sum to 0.0
    xorpd   %xmm0, %xmm0

    # Check if row is empty
    cmpq    %rsi, %rax
    jge     .Lstore_sum

.Linner_loop:
    # Load column index col[k]
    movq    (%rcx, %rax, 8), %r11

    # Load val[k]
    movsd   (%r8, %rax, 8), %xmm1

    # Multiply by x[col[k]]
    mulsd   (%r9, %r11, 8), %xmm1

    # Accumulate into sum
    addsd   %xmm1, %xmm0

    # Next nonzero
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore_sum:
    # Store sum into y[i]
    movsd   %xmm0, (%r10)

    # Advance to next row
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow_loop

.Lreturn:
    ret

.size spmv, .-spmv
