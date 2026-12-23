    .globl spmv
    .text
    .type spmv, @function
spmv:
    # args:  rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp)=y
    # We do not need ncols after entry.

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
    movq    (%rcx, %r10, 8), %rsi   # idx = col[k]
    movsd   (%r8, %r10, 8), %xmm2   # v = val[k]
    mulsd   (%r9, %rsi, 8), %xmm2   # v * x[idx]
    addsd   %xmm2, %xmm1            # s += ...
    incq    %r10
    cmpq    %r10, %r11
    jg      .scalar_loop

.store_row:
    movq    8(%rsp), %rsi           # y pointer (caller-saved)
    movsd   %xmm1, (%rsi, %rax, 8)  # y[i] = s
    incq    %rax
    jmp     .row_loop

.done:
    ret
