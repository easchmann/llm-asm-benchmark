    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (SysV AMD64):
    # rdi = nrows
    # rsi = ncols        (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y (7th arg) is on the stack at [rsp+8]

    movq 8(%rsp), %r10        # r10 = y

    xorq %rax, %rax           # rax = i = 0

.row_loop:
    cmpq %rdi, %rax
    jge  .done

    movq (%rdx,%rax,8), %r11      # r11 = rowptr[i]   (start)
    movq 8(%rdx,%rax,8), %r12     # r12 = rowptr[i+1] (end)

    xorpd %xmm0, %xmm0            # sum = 0.0

.inner_loop:
    cmpq %r12, %r11
    jge  .store

    movq   (%rcx,%r11,8), %r13    # r13 = col[k]
    movsd  (%r8,%r11,8), %xmm1    # xmm1 = val[k]
    movsd  (%r9,%r13,8), %xmm2    # xmm2 = x[col[k]]
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    incq %r11
    jmp  .inner_loop

.store:
    movsd %xmm0, (%r10,%rax,8)    # y[i] = sum
    incq  %rax
    jmp   .row_loop

.done:
    ret

    .size spmv, .-spmv
