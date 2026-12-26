.text
.globl spmv
.type spmv, @function
spmv:
    # The seventh argument, y, is passed on the stack.
    movq    8(%rsp), %r10           # r10 = y
    leaq    (%r10,%rdi,8), %rdi     # rdi = one-past-the-end of y

.Lrow_loop:
    xorpd   %xmm0, %xmm0            # s = 0.0
    movq    (%rdx), %rsi            # k = rowptr[i]
    movq    8(%rdx), %r11           # r11 = rowptr[i + 1]

.Linner_test:
    cmpq    %r11, %rsi
    jge     .Linner_done

    movsd   (%r8,%rsi,8), %xmm1     # val[k]
    movq    (%rcx,%rsi,8), %rax     # col[k]
    mulsd   (%r9,%rax,8), %xmm1     # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # s += product

    incq    %rsi
    jmp     .Linner_test

.Linner_done:
    movsd   %xmm0, (%r10)           # y[i] = s
    addq    $8, %rdx                # advance rowptr
    addq    $8, %r10                # advance y
    cmpq    %rdi, %r10
    jne     .Lrow_loop

    ret
.size spmv, .-spmv

.section .note.GNU-stack,"",@progbits
