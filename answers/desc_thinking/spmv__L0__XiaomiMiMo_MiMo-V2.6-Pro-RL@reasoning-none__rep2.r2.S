    .globl spmv
    .text
spmv:
    # SysV args:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y   (stack arg)

    xorl    %eax, %eax              # i = 0

.row_loop:
    cmpq    %rdi, %rax
    jge     .done

    movq    (%rdx, %rax, 8), %r10   # k = rowptr[i]
    movq    8(%rdx, %rax, 8), %r11  # kend = rowptr[i+1]

    xorpd   %xmm1, %xmm1            # s = 0.0

    cmpq    %r10, %r11
    jle     .store_row

.scalar_loop:
    movq    (%rcx, %r10, 8), %r12   # idx = col[k]
    movsd   (%r8, %r10, 8), %xmm2   # v = val[k]
    mulsd   (%r9, %r12, 8), %xmm2   # v * x[idx]
    addsd   %xmm2, %xmm1            # s += ...
    incq    %r10
    cmpq    %r10, %r11
    jg      .scalar_loop

.store_row:
    movq    8(%rsp), %r12           # y pointer
    movsd   %xmm1, (%r12, %rax, 8)  # y[i] = s
    incq    %rax
    jmp     .row_loop

.done:
    ret
