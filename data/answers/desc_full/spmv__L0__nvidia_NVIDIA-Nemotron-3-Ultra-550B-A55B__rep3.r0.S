.section .text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    #   rdi = nrows
    #   rsi = ncols (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   [rsp+8] = y  (7th argument on stack)

    movq    8(%rsp), %r10          # y pointer

    testq   %rdi, %rdi
    jle     .Lend                  # nrows == 0 (should not happen per spec)

.Lrow_loop:
    movq    (%rdx), %rax           # start = rowptr[i]
    movq    8(%rdx), %r11          # end   = rowptr[i+1]
    addq    $8, %rdx               # advance rowptr for next row

    xorpd   %xmm0, %xmm0           # sum = 0.0

    cmpq    %rax, %r11
    jle     .Lstore_sum            # empty row

    # Inner loop: process 4 elements per iteration
.Linner_loop:
    leaq    3(%rax), %rsi          # rsi = k+3
    cmpq    %rsi, %r11
    jl      .Lremainder            # fewer than 4 elements left

    # Element 0
    movq    (%rcx,%rax,8), %rsi    # col[k]
    movsd   (%r9,%rsi,8), %xmm1    # x[col[k]]
    mulsd   (%r8,%rax,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0

    # Element 1
    movq    8(%rcx,%rax,8), %rsi   # col[k+1]
    movsd   (%r9,%rsi,8), %xmm1
    mulsd   8(%r8,%rax,8), %xmm1
    addsd   %xmm1, %xmm0

    # Element 2
    movq    16(%rcx,%rax,8), %rsi  # col[k+2]
    movsd   (%r9,%rsi,8), %xmm1
    mulsd   16(%r8,%rax,8), %xmm1
    addsd   %xmm1, %xmm0

    # Element 3
    movq    24(%rcx,%rax,8), %rsi  # col[k+3]
    movsd   (%r9,%rsi,8), %xmm1
    mulsd   24(%r8,%rax,8), %xmm1
    addsd   %xmm1, %xmm0

    addq    $4, %rax
    jmp     .Linner_loop

.Lremainder:
    cmpq    %rax, %r11
    jle     .Lstore_sum
    movq    (%rcx,%rax,8), %rsi
    movsd   (%r9,%rsi,8), %xmm1
    mulsd   (%r8,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lremainder

.Lstore_sum:
    movsd   %xmm0, (%r10)
    addq    $8, %r10

    decq    %rdi
    jne     .Lrow_loop

.Lend:
    ret
.size spmv, .-spmv
