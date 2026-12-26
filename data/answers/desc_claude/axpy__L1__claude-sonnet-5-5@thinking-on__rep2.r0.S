    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0
    # main loop: 16 doubles per iteration
.Lloop16:
    cmpq $16, %rdi
    jb .Lcheck4
    vmulpd (%rsi), %ymm0, %ymm1
    vmulpd 32(%rsi), %ymm0, %ymm2
    vmulpd 64(%rsi), %ymm0, %ymm3
    vmulpd 96(%rsi), %ymm0, %ymm4
    vaddpd (%rdx), %ymm1, %ymm1
    vaddpd 32(%rdx), %ymm2, %ymm2
    vaddpd 64(%rdx), %ymm3, %ymm3
    vaddpd 96(%rdx), %ymm4, %ymm4
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)
    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rdi
    jmp .Lloop16

.Lcheck4:
    cmpq $4, %rdi
    jb .Ltail
    vmulpd (%rsi), %ymm0, %ymm1
    vaddpd (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    jmp .Lcheck4

.Ltail:
    testq %rdi, %rdi
    jz .Ldone
.Lscalar:
    vmulsd (%rsi), %xmm0, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
