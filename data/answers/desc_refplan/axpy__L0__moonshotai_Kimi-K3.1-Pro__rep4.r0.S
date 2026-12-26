    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rax = n rounded down to a multiple of four; rcx = i.
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

    # Broadcast a to all four lanes of ymm0, preserving a in xmm0's low lane.
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    addq    $1, %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
