    .text
    .globl scal
    .type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
