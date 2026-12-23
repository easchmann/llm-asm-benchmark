        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # rcx = n rounded down to a multiple of four
        movq    %rdi, %rcx
        andq    $-4, %rcx

        # Preserve scalar a in xmm0 and broadcast it for the vector loop.
        vbroadcastsd %xmm0, %ymm1
        xorl    %eax, %eax              # i = 0

        testq   %rcx, %rcx
        je      .Ltail_test

.Lvector_loop:
        vmovupd (%rsi,%rax,8), %ymm2
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm3
        vmovupd %ymm3, (%rdx,%rax,8)

        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lvector_loop

.Ltail_test:
        cmpq    %rdi, %rax
        jae     .Ldone

.Lscalar_loop:
        vmovsd  (%rsi,%rax,8), %xmm2
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm3
        vmovsd  %xmm3, (%rdx,%rax,8)

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
