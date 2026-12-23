.text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast a to all four lanes; its low lane remains available for
    # the scalar loop.
    vbroadcastsd %xmm0, %ymm0

    xorl %ecx, %ecx              # i = 0
    movq %rdi, %rax
    andq $-4, %rax               # rax = n rounded down to a multiple of 4

    testq %rax, %rax
    je .Lscalar_test

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvector_loop

.Lscalar_test:
    cmpq %rdi, %rcx
    jge .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
