        .text
        .globl  scal
        .type   scal, @function
scal:
        # rdi = n, xmm0 = a, rsi = x
        vbroadcastsd    %xmm0, %ymm1
        xorl            %eax, %eax          # i = 0

        movq            %rdi, %rcx
        andq            $-4, %rcx            # vectorized element count

.Lvector_loop:
        cmpq            %rcx, %rax
        jae             .Ltail

        vmovupd         (%rsi,%rax,8), %ymm2
        vmulpd          %ymm1, %ymm2, %ymm2
        vmovupd         %ymm2, (%rsi,%rax,8)

        addq            $4, %rax
        jmp             .Lvector_loop

.Ltail:
        cmpq            %rdi, %rax
        jae             .Ldone

        vmovsd          (%rsi,%rax,8), %xmm2
        vmulsd          %xmm0, %xmm2, %xmm2
        vmovsd          %xmm2, (%rsi,%rax,8)

        incq            %rax
        jmp             .Ltail

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
