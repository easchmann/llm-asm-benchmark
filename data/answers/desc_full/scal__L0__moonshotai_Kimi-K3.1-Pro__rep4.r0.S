    .text
    .p2align 4
    .globl scal
    .type scal, @function
scal:
    /* n is in %rdi, a in %xmm0, and x in %rsi. */
    vbroadcastsd %xmm0, %ymm1

    cmpq $4, %rdi
    jb .Ltail_check

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)

    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jae .Lvector_loop

.Ltail_check:
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    vmulsd (%rsi), %xmm0, %xmm2
    vmovsd %xmm2, (%rsi)

    addq $8, %rsi
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
