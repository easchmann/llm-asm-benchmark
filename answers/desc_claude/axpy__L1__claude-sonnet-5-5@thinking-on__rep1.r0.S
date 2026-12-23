    .text
    .globl axpy
    .type axpy, @function
axpy:
    xorq    %rcx, %rcx              # i = 0
    cmpq    $8, %rdi
    jl      .Ltail_check

    vbroadcastsd %xmm0, %ymm1       # ymm1 = a in all lanes
    movq    %rdi, %r8
    andq    $-8, %r8                # r8 = n rounded down to a multiple of 8

.Lvec8:
    vmulpd  (%rsi,%rcx,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rcx,8), %ymm1, %ymm3
    vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2
    vaddpd  32(%rdx,%rcx,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rdx,%rcx,8)
    vmovupd %ymm3, 32(%rdx,%rcx,8)
    addq    $8, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec8
    vzeroupper

.Ltail_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx,%rcx,8), %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
