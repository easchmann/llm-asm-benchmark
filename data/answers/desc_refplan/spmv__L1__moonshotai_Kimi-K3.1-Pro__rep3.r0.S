        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        # Load the seventh argument, y, from its entry-stack location.
        movq    8(%rsp), %r10

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %rax          # k = rowptr[i]
        movq    8(%rdx), %rsi         # end = rowptr[i + 1]
        vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0

        cmpq    %rsi, %rax
        jge     .Lstore

        .p2align 4
.Linner:
        movq    (%rcx,%rax,8), %r11   # r11 = col[k]
        vmovsd  (%r8,%rax,8), %xmm1   # xmm1 = val[k]
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0   # sum += val[k] * x[col[k]]

        incq    %rax
        cmpq    %rsi, %rax
        jl      .Linner

.Lstore:
        vmovsd  %xmm0, (%r10)         # y[i] = sum (also for empty rows)
        addq    $8, %rdx
        addq    $8, %r10
        decq    %rdi
        jne     .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
