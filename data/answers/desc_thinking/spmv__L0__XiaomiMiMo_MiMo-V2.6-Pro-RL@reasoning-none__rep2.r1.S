    .globl spmv
    .text
spmv:
    pushq   %rbx
    pushq   %r12

    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   32(%rsp) = y  (after 2 pushes: 8 ret + 24 = 32)

    vpxor   %ymm0, %ymm0, %ymm0     # zero acc
    xorl    %eax, %eax              # i = 0

.row_loop:
    cmpq    %rdi, %rax
    jge     .done

    movq    (%rdx, %rax, 8), %rbx   # k = rowptr[i]
    movq    8(%rdx, %rax, 8), %r12  # kend = rowptr[i+1]

    vpxor   %ymm1, %ymm1, %ymm1     # zero accumulator for this row

    cmpq    %rbx, %r12
    jle     .store_row

    # Determine loop count
    movq    %r12, %r10
    subq    %rbx, %r10              # r10 = kend - k (number of nonzeros)

    # Use scalar loop (accumulate into xmm1, lane 0)
.scalar_loop:
    movq    (%rcx, %rbx, 8), %r11   # idx = col[k]
    movsd   (%r8, %rbx, 8), %xmm2   # v = val[k]
    mulsd   (%r9, %r11, 8), %xmm2   # v * x[col[k]]
    addsd   %xmm2, %xmm1            # acc += ...
    incq    %rbx
    cmpq    %rbx, %r12
    jg      .scalar_loop

.store_row:
    movq    32(%rsp), %r11          # y pointer
    movsd   %xmm1, (%r11, %rax, 8)  # y[i] = acc
    incq    %rax
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
