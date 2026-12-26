.text
.globl axpy
.type axpy, @function
axpy:
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx
    vbroadcastsd %xmm0, %ymm0

.Lvector_test:
    cmpq    %rax, %rcx
    jge     .Lscalar_test

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_test

.Lscalar_test:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_test

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
