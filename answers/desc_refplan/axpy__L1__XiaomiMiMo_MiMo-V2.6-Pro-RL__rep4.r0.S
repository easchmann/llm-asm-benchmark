/* axpy: y[i] <- a * x[i] + y[i], for i = 0 .. n-1
   System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx
   Uses AVX (256-bit) for the vector part and VEX scalar ops for the tail. */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        vbroadcastsd    %xmm0, %ymm0        /* a in all 4 double lanes (low lane still a) */

        movq            %rdi, %rax
        andq            $-4, %rax           /* rax = n & ~3 : end of the vector part */
        xorl            %ecx, %ecx          /* i = 0 */
        jmp             .Lvec_test

.Lvec_loop:
        vmovupd         (%rsi,%rcx,8), %ymm1
        vmulpd          %ymm0, %ymm1, %ymm1 /* a * x[i..i+3] */
        vaddpd          (%rdx,%rcx,8), %ymm1, %ymm1 /* + y[i..i+3] */
        vmovupd         %ymm1, (%rdx,%rcx,8)
        addq            $4, %rcx

.Lvec_test:
        cmpq            %rax, %rcx          /* rcx < n & ~3 ? */
        jl              .Lvec_loop

        jmp             .Lsca_test

.Lsca_loop:
        vmovsd          (%rsi,%rcx,8), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1 /* a * x[i] */
        vaddsd          (%rdx,%rcx,8), %xmm1, %xmm1 /* + y[i] */
        vmovsd          %xmm1, (%rdx,%rcx,8)
        addq            $1, %rcx

.Lsca_test:
        cmpq            %rdi, %rcx          /* rcx < n ? */
        jl              .Lsca_loop

        vzeroupper
        ret
        .size   axpy, .-axpy

        .section        .note.GNU-stack,"",@progbits
