.text
.globl axpy
.type axpy, @function
axpy:
    # q = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx              # i = 0

    # Replicate a across all four double-precision lanes.
    vbroadcastsd %xmm0, %ymm1

.Lvector_test:
    cmpq    %rax, %rcx
    jge     .Lscalar_test

    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_test

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
