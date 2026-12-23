    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
.Laxpy_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Laxpy_loop

    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
