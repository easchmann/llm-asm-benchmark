    .text
    .globl  axpy
    .type   axpy, @function
axpy:
.Lloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
