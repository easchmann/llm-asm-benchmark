        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* System V: n = rdi, a = xmm0, x = rsi, y = rdx */

        /* broadcast the scalar a to all four 64-bit lanes (lane 0 keeps a) */
        vbroadcastsd    %xmm0, %ymm0

        /* rax = n & -4 = end of the 4-element vector part */
        movq            %rdi, %rax
        andq            $-4, %rax

        xorl            %ecx, %ecx          /* i = 0 */

.Lvec:
        cmpq            %rax, %rcx
        jae             .Lscalar

        vmovupd         (%rsi,%rcx,8), %ymm1        /* x[i..i+3]       */
        vmulpd          %ymm0, %ymm1, %ymm1          /* * a             */
        vaddpd          (%rdx,%rcx,8), %ymm1, %ymm1  /* + y[i..i+3]     */
        vmovupd         %ymm1, (%rdx,%rcx,8)         /* -> y[i..i+3]    */

        addq            $4, %rcx
        jmp             .Lvec

.Lscalar:
        cmpq            %rdi, %rcx
        jae             .Ldone

        vmovsd          (%rsi,%rcx,8), %xmm1         /* x[i]            */
        vmulsd          %xmm0, %xmm1, %xmm1          /* * a             */
        vaddsd          (%rdx,%rcx,8), %xmm1, %xmm1  /* + y[i]          */
        vmovsd          %xmm1, (%rdx,%rcx,8)         /* -> y[i]         */

        incq            %rcx
        jmp             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
