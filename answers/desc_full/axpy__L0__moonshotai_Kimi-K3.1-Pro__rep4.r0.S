    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a to all four lanes of ymm1.
    vbroadcastsd %xmm0, %ymm1

    cmpq $16, %rdi
    jb .Lcheck_four

    .p2align 4
.Lloop_sixteen:
    vmovupd   0(%rsi), %ymm2
    vmovupd   0(%rdx), %ymm3
    vmovupd  32(%rsi), %ymm4
    vmovupd  32(%rdx), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  64(%rdx), %ymm7
    vmovupd  96(%rsi), %ymm8
    vmovupd  96(%rdx), %ymm9

    vmulpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm1, %ymm6, %ymm6
    vmulpd %ymm1, %ymm8, %ymm8

    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm9, %ymm8, %ymm8

    vmovupd %ymm2,   0(%rdx)
    vmovupd %ymm4,  32(%rdx)
    vmovupd %ymm6,  64(%rdx)
    vmovupd %ymm8,  96(%rdx)

    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rdi
    cmpq $16, %rdi
    jae .Lloop_sixteen

.Lcheck_four:
    cmpq $4, %rdi
    jb .Ltail

    .p2align 4
.Lloop_four:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jae .Lloop_four

.Ltail:
    # At most three elements remain.
    testq $2, %rdi
    je .Ltail_one

    vmovupd (%rsi), %xmm2
    vmovupd (%rdx), %xmm3
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm3, %xmm2, %xmm2
    vmovupd %xmm2, (%rdx)

    addq $16, %rsi
    addq $16, %rdx

.Ltail_one:
    testq $1, %rdi
    je .Ldone

    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
