    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    # Load the seventh argument (y) and initialize the CSR position.
    movq    8(%rsp), %rsi          # %rsi = y
    movq    (%rdx), %r10           # %r10 = rowptr[0]
    addq    $8, %rdx               # %rdx -> rowptr[1]

.Lspmv_row:
    movq    (%rdx), %r11           # %r11 = rowptr[i + 1]
    addq    $8, %rdx
    xorpd   %xmm0, %xmm0           # sum = 0.0

    cmpq    %r11, %r10
    jge     .Lspmv_row_done        # Also handles empty rows

.Lspmv_inner:
    movq    (%rcx,%r10,8), %rax    # column index
    movsd   (%r8,%r10,8), %xmm1    # matrix value
    mulsd   (%r9,%rax,8), %xmm1    # value * x[column]
    addsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %r11, %r10
    jl      .Lspmv_inner

.Lspmv_row_done:
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    movq    %r11, %r10             # Start of the next row
    decq    %rdi
    jnz     .Lspmv_row

    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
