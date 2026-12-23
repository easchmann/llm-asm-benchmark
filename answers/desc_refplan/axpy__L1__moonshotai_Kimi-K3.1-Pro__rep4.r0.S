    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a to four double-precision lanes.  Its low lane remains a.
    vbroadcastsd %xmm0, %ymm0

    # rax = n rounded down to a multiple of four; rcx = element index.
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

.Lvector_test:
    cmpq %rax, %rcx
    jge .Lscalar_test

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    jmp .Lvector_test

.Lscalar_test:
    cmpq %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    addq $1, %rcx
    jmp .Lscalar_test

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
