        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        # Arguments:
        #   rdi = nrows
        #   rsi = ncols (unused)
        #   rdx = rowptr
        #   rcx = col
        #   r8  = val
        #   r9  = x
        #   8(%rsp) = y

        movq    8(%rsp), %r10           # y
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %r11            # k = rowptr[i]
        movq    8(%rdx), %rsi           # end = rowptr[i + 1]
        addq    $8, %rdx
        xorpd   %xmm0, %xmm0            # sum = 0.0

        cmpq    %r11, %rsi
        jle     .Lstore                 # empty row

        .p2align 4
.Lnonzero:
        movq    (%rcx,%r11,8), %rax     # column index
        movsd   (%r8,%r11,8), %xmm1     # val[k]
        mulsd   (%r9,%rax,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0

        incq    %r11
        cmpq    %r11, %rsi
        jg      .Lnonzero

.Lstore:
        movsd   %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        decq    %rdi
        jne     .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
