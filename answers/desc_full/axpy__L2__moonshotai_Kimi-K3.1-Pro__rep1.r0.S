        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        # Broadcast a to all four lanes of %ymm0.
        vmovddup        %xmm0, %xmm0
        vinsertf128     $1, %xmm0, %ymm0, %ymm0

        cmpq            $4, %rdi
        jb              .Ltail

        .p2align 4
.Lvector_loop:
        vmulpd          (%rsi), %ymm0, %ymm1
        vaddpd          (%rdx), %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx)

        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %rdi
        cmpq            $4, %rdi
        jae             .Lvector_loop

.Ltail:
        testq           %rdi, %rdi
        jz              .Ldone

        .p2align 4
.Lscalar_loop:
        vmulsd          (%rsi), %xmm0, %xmm1
        vaddsd          (%rdx), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdx)

        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rdi
        jne             .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
