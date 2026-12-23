    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm1       # ymm1 = a in all lanes
    cmpq $8, %rdi
    jl .Lcheck4

.Lloop8:
    vmulpd (%rsi), %ymm1, %ymm2
    vmulpd 32(%rsi), %ymm1, %ymm3
    vaddpd (%rdx), %ymm2, %ymm2
    vaddpd 32(%rdx), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm3, 32(%rdx)
    addq $64, %rsi
    addq $64, %rdx
    subq $8, %rdi
    cmpq $8, %rdi
    jge .Lloop8

.Lcheck4:
    cmpq $4, %rdi
    jl .Lcheck1
    vmulpd (%rsi), %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi

.Lcheck1:
    testq %rdi, %rdi
    jle .Ldone

.Lscalar:
    vmulsd (%rsi), %xmm0, %xmm2
    vaddsd (%rdx), %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
