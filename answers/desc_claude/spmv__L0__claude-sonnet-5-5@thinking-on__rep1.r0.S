        .text
        .globl spmv
        .type spmv, @function
spmv:
        movq    8(%rsp), %r10           # y
        pushq   %rbx
        xorq    %rax, %rax              # i = 0
.Lrow:
        cmpq    %rdi, %rax
        jge     .Ldone
        movq    (%rdx,%rax,8), %rsi     # k = rowptr[i]
        movq    8(%rdx,%rax,8), %r11    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # s = 0.0
.Lk:
        cmpq    %r11, %rsi
        jge     .Lstore
        movq    (%rcx,%rsi,8), %rbx     # col[k]
        movsd   (%r8,%rsi,8), %xmm1     # val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # * x[col[k]]
        addsd   %xmm1, %xmm0            # s += ...
        incq    %rsi
        jmp     .Lk
.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = s
        incq    %rax
        jmp     .Lrow
.Ldone:
        popq    %rbx
        ret
        .size spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
