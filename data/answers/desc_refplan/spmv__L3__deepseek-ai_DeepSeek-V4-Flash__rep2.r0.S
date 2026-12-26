    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y from the stack (7th argument at 8(%rsp))
    movq    8(%rsp), %r10

    # rdi = remaining rows, rdx points to rowptr[i], r10 points to y[i]
    # Loop over each row
.row_loop:
    testq   %rdi, %rdi
    jz      .done

    # k = rowptr[i]
    movq    (%rdx), %rax
    # end = rowptr[i+1]
    movq    8(%rdx), %rsi

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    # Inner loop: for (k; k < end; k++)
.inner_loop:
    cmpq    %rsi, %rax
    jge     .end_inner

    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11

    # load val[k] into xmm1
    movsd   (%r8,%rax,8), %xmm1

    # multiply by x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1

    # accumulate sum
    addsd   %xmm1, %xmm0

    # k++
    incq    %rax
    jmp     .inner_loop

.end_inner:
    # store sum to y[i]
    movsd   %xmm0, (%r10)

    # advance pointers
    addq    $8, %rdx        # rowptr++
    addq    $8, %r10        # y++
    decq    %rdi            # rows--

    jmp     .row_loop

.done:
    ret
    .size spmv, .-spmv
