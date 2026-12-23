    .text
    .globl axpy
    .type axpy, @function
    .p2align 4
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1
    movq %rdi, %rcx

    # Process 16 doubles per iteration.
    cmpq $16, %rcx
    jb .Lcheck_vec4
    .p2align 4
.Lloop16:
    vmulpd   (%rsi), %ymm1, %ymm2
    vmulpd 32(%rsi), %ymm1, %ymm3
    vmulpd 64(%rsi), %ymm1, %ymm4
    vmulpd 96(%rsi), %ymm1, %ymm5

    vaddpd   (%rdx), %ymm2, %ymm2
    vaddpd 32(%rdx), %ymm3, %ymm3
    vaddpd 64(%rdx), %ymm4, %ymm4
    vaddpd 96(%rdx), %ymm5, %ymm5

    vmovupd %ymm2,   (%rdx)
    vmovupd %ymm3, 32(%rdx)
    vmovupd %ymm4, 64(%rdx)
    vmovupd %ymm5, 96(%rdx)

    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rcx
    cmpq $16, %rcx
    jae .Lloop16

    # Process remaining complete groups of four doubles.
.Lcheck_vec4:
    cmpq $4, %rcx
    jb .Ltail
    .p2align 4
.Lloop4:
    vmulpd (%rsi), %ymm1, %ymm2
    vaddpd (%rdx), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lloop4

    # Scalar remainder: zero to three elements.
.Ltail:
    testq %rcx, %rcx
    je .Ldone
    .p2align 4
.Lscalar:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd (%rdx), %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
