        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* rdi = n, xmm0 = a, rsi = x, rdx = y */
        vbroadcastsd    %xmm0, %ymm0
        movq            %rdi, %rcx

        cmpq            $4, %rcx
        jb              .Ltail

        .p2align 4
.Lvector_loop:
        vmovupd         (%rsi), %ymm1
        vmulpd          %ymm0, %ymm1, %ymm1
        vaddpd          (%rdx), %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx)

        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %rcx
        cmpq            $4, %rcx
        jae             .Lvector_loop

.Ltail:
        testq           %rcx, %rcx
        jz              .Ldone

        .p2align 4
.Lscalar_loop:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1
        vaddsd          (%rdx), %xmm1, %xmm1
        vmovsd          %xmm1, (%rdx)

        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rcx
        jnz             .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
