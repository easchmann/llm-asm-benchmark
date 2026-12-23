        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        movq    16(%rsp), %r10          # y (seventh argument)

        xorl    %r11d, %r11d            # i = 0
.Lrow_loop:
        cmpq    %rdi, %r11
        jge     .Ldone

        movq    (%rdx,%r11,8), %rax     # k = rowptr[i]
        movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
        pxor    %xmm0, %xmm0            # sum = 0.0

        cmpq    %rbx, %rax
        jge     .Lstore_row             # empty row

.Lnonzero_loop:
        movq    (%rcx,%rax,8), %rsi     # column index
        movsd   (%r8,%rax,8), %xmm1     # val[k]
        mulsd   (%r9,%rsi,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0

        incq    %rax
        cmpq    %rbx, %rax
        jl      .Lnonzero_loop

.Lstore_row:
        movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
        incq    %r11
        jmp     .Lrow_loop

.Ldone:
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
