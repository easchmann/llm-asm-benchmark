        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # rax = n rounded down to a multiple of four.
        movq    %rdi, %rax
        andq    $-4, %rax

        # Broadcast a to all four lanes of ymm0 using AVX instructions.
        vunpcklpd       %xmm0, %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        xorl    %ecx, %ecx
        testq   %rax, %rax
        je      .Lscalar_test

        .p2align 4,,15
.Lvector_loop:
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rcx,8)

        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvector_loop

.Lscalar_test:
        cmpq    %rdi, %rcx
        jae     .Ldone

        .p2align 4,,15
.Lscalar_loop:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rcx,8)

        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
