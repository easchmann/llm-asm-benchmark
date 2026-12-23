        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        # Load the seventh argument, y, from the stack.
        movq    8(%rsp), %r10

.Lrow_loop:
        # rax = k = rowptr[i], rsi = end = rowptr[i + 1].
        movq    (%rdx), %rax
        movq    8(%rdx), %rsi

        # xmm0 = 0.0
        vxorpd  %xmm0, %xmm0, %xmm0

        cmpq    %rsi, %rax
        jge     .Lrow_done

.Lnonzero_loop:
        # r11 = col[k]
        movq    (%rcx,%rax,8), %r11

        # sum += val[k] * x[col[k]]
        vmovsd  (%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lnonzero_loop

.Lrow_done:
        # Store y[i], including 0.0 for an empty row.
        vmovsd  %xmm0, (%r10)

        addq    $8, %rdx
        addq    $8, %r10
        decq    %rdi
        jne     .Lrow_loop

        vzeroupper
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
