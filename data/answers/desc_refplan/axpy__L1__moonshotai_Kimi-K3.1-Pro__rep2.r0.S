        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        vbroadcastsd    %xmm0, %ymm0
        movq            %rdi, %rax
        andq            $-4, %rax
        xorl            %ecx, %ecx

.Lvector_loop:
        cmpq            %rax, %rcx
        jge             .Lscalar_loop

        vmovupd         (%rsi,%rcx,8), %ymm1
        vmovupd         (%rdx,%rcx,8), %ymm2
        vmulpd          %ymm0, %ymm1, %ymm1
        vaddpd          %ymm2, %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx,%rcx,8)

        addq            $4, %rcx
        jmp             .Lvector_loop

.Lscalar_loop:
        cmpq            %rdi, %rcx
        jge             .Ldone

        vmovsd          (%rsi,%rcx,8), %xmm1
        vmovsd          (%rdx,%rcx,8), %xmm2
        vmulsd          %xmm0, %xmm1, %xmm1
        vaddsd          %xmm2, %xmm1, %xmm1
        vmovsd          %xmm1, (%rdx,%rcx,8)

        addq            $1, %rcx
        jmp             .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
