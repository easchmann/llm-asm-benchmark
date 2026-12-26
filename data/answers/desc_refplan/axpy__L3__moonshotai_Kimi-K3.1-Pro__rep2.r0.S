    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

    testq %rax, %rax
    je .Lscalar_check

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvector_loop

.Lscalar_check:
    cmpq %rdi, %rcx
    jae .Ldone

.Lscalar_loop:
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    incq %rcx
    cmpq %rdi, %rcx
    jb .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
