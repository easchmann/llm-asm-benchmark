    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a into all four lanes; xmm0 still contains a.
    vbroadcastsd %xmm0, %ymm0

    # rax = n rounded down to a multiple of 4, rcx = element index.
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

.Lvector_loop:
    cmpq %rax, %rcx
    jae .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jae .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rcx,8)

    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
