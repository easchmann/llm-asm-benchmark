.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y
    movq    8(%rsp), %r10

.Lrow_loop:
    movq    (%rdx), %rax          # rax = current nonzero position
    movq    8(%rdx), %rsi         # rsi = end position for this row
    addq    $8, %rdx
    xorpd   %xmm0, %xmm0          # sum = 0.0

    cmpq    %rsi, %rax
    je      .Lrow_done            # empty row

.Lnonzero_loop:
    movq    (%rcx,%rax,8), %r11   # column index
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%r11,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lnonzero_loop

.Lrow_done:
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %rdi
    jne     .Lrow_loop

    ret
.size spmv, .-spmv

.section .note.GNU-stack,"",@progbits
