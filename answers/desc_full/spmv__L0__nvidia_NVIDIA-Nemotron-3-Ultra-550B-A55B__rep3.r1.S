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
    movq    %rdi, %r11             # save nrows in r11 (loop counter)

    testq   %r11, %r11
    jle     .Lend                  # nrows == 0 (should not happen per spec)

.Lrow_loop:
    movq    (%rdx), %rax           # start = rowptr[i]
    movq    8(%rdx), %r12          # end   = rowptr[i+1]
    addq    $8, %rdx               # advance rowptr for next row

    xorpd   %xmm0, %xmm0           # sum = 0.0

    cmpq    %rax, %r12
    jle     .Lstore_sum            # empty row

    # Inner loop: process elements
.Linner_loop:
    cmpq    %rax, %r12
    jle     .Lstore_sum            # no more elements

    # Load col[k]
    movq    (%rcx,%rax,8), %rsi
    # Load x[col[k]]
    movsd   (%r9,%rsi,8), %xmm1
    # Multiply by val[k]
    mulsd   (%r8,%rax,8), %xmm1
    # Accumulate
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Linner_loop

.Lstore_sum:
    movsd   %xmm0, (%r10)
    addq    $8, %r10

    decq    %r11
    jne     .Lrow_loop

.Lend:
    ret
.size spmv, .-spmv
