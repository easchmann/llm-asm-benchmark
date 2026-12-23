    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm0
    movq %rdi, %rcx

    # Process 16 elements per iteration.
    cmpq $16, %rcx
    jb .Lcheck_four

    .p2align 4
.Lloop_sixteen:
    vmulpd   0(%rsi), %ymm0, %ymm1
    vaddpd   0(%rdx), %ymm1, %ymm1
    vmovupd  %ymm1,   0(%rdx)

    vmulpd  32(%rsi), %ymm0, %ymm2
    vaddpd  32(%rdx), %ymm2, %ymm2
    vmovupd  %ymm2,  32(%rdx)

    vmulpd  64(%rsi), %ymm0, %ymm3
    vaddpd  64(%rdx), %ymm3, %ymm3
    vmovupd  %ymm3,  64(%rdx)

    vmulpd  96(%rsi), %ymm0, %ymm4
    vaddpd  96(%rdx), %ymm4, %ymm4
    vmovupd  %ymm4,  96(%rdx)

    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rcx
    cmpq $16, %rcx
    jae .Lloop_sixteen

.Lcheck_four:
    # Process remaining complete groups of four elements.
    cmpq $4, %rcx
    jb .Lcheck_tail

    .p2align 4
.Lloop_four:
    vmulpd  (%rsi), %ymm0, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lloop_four

.Lcheck_tail:
    testq %rcx, %rcx
    jz .Ldone

    # Zero to three scalar elements remain.
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
