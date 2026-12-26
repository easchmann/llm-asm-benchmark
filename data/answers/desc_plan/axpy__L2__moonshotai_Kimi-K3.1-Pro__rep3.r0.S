    .text
    .globl axpy
    .type axpy, @function
    .p2align 4
axpy:
    # YMM1 = { a, a, a, a }, preserving XMM0 for the scalar tail.
    vmovddup %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    cmpq $4, %rdi
    jb .Ltail_test

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jae .Lvector_loop

.Ltail_test:
    testq %rdi, %rdi
    je .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rdx), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
