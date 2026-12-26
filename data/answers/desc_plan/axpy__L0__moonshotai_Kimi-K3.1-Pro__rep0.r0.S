        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        # Broadcast a from XMM0 into all four lanes of YMM1.
        vmovddup        %xmm0, %xmm1
        vinsertf128     $1, %xmm1, %ymm1, %ymm1

        xorl            %eax, %eax          # i = 0
        movq            %rdi, %rcx
        andq            $-4, %rcx           # nv = n rounded down to a multiple of 4

.Lvector_loop:
        cmpq            %rcx, %rax
        jge             .Lscalar_loop

        vmovupd         (%rsi,%rax,8), %ymm2
        vmovupd         (%rdx,%rax,8), %ymm3
        vmulpd          %ymm1, %ymm2, %ymm2
        vaddpd          %ymm3, %ymm2, %ymm2
        vmovupd         %ymm2, (%rdx,%rax,8)

        addq            $4, %rax
        jmp             .Lvector_loop

.Lscalar_loop:
        cmpq            %rdi, %rax
        jge             .Ldone

        vmovsd          (%rsi,%rax,8), %xmm2
        vmulsd          %xmm0, %xmm2, %xmm2
        vmovsd          (%rdx,%rax,8), %xmm3
        vaddsd          %xmm3, %xmm2, %xmm2
        vmovsd          %xmm2, (%rdx,%rax,8)

        incq            %rax
        jmp             .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
