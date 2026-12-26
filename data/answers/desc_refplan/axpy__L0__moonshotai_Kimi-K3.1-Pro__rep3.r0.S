    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast a to four double-precision lanes.  Its low lane remains
    # available in xmm0 for the scalar remainder.
    vbroadcastsd %xmm0, %ymm0

    # rax = n rounded down to a multiple of four.
    movq %rdi, %rax
    andq $-4, %rax

    # rcx = i
    xorl %ecx, %ecx
    cmpq %rax, %rcx
    jge .Lscalar_test

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

.Lscalar_test:
    cmpq %rdi, %rcx
    jge .Ldone

.Lscalar_loop:
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1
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
