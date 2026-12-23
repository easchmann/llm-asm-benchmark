.text
.globl axpy
.type axpy, @function

axpy:
    # Broadcast a to all four lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    # Process 16 doubles per iteration.
    cmpq $16, %rdi
    jl .Lcheck4

.p2align 4
.Lloop16:
    vmulpd   0(%rsi), %ymm0, %ymm1
    vmulpd  32(%rsi), %ymm0, %ymm2
    vmulpd  64(%rsi), %ymm0, %ymm3
    vmulpd  96(%rsi), %ymm0, %ymm4

    vaddpd   0(%rdx), %ymm1, %ymm1
    vaddpd  32(%rdx), %ymm2, %ymm2
    vaddpd  64(%rdx), %ymm3, %ymm3
    vaddpd  96(%rdx), %ymm4, %ymm4

    vmovupd %ymm1,   0(%rdx)
    vmovupd %ymm2,  32(%rdx)
    vmovupd %ymm3,  64(%rdx)
    vmovupd %ymm4,  96(%rdx)

    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rdi
    cmpq $16, %rdi
    jge .Lloop16

.Lcheck4:
    # Process four doubles per iteration while possible.
    cmpq $4, %rdi
    jl .Ltail

.p2align 4
.Lloop4:
    vmulpd (%rsi), %ymm0, %ymm1
    vaddpd (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lloop4

.Ltail:
    testq %rdi, %rdi
    jz .Ldone

.p2align 4
.Lscalar:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jne .Lscalar

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits
