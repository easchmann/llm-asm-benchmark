/* dot product: double dot(long n, const double *x, const double *y)
 * n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA)
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd          %xmm0, %xmm0, %xmm0     /* 4 independent accumulators */
        vxorpd          %xmm1, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vxorpd          %xmm3, %xmm3, %xmm3

        xorq            %rax, %rax              /* i = 0 */

        cmpq            $16, %rdi
        jl              .Lreduce4               /* fewer than 16 elements */

        movq            %rdi, %rcx
        subq            $16, %rcx                /* last valid start index */

        .p2align 4
.Lloop16:
        vmovupd         (%rsi,%rax,8), %ymm4
        vmovupd         32(%rsi,%rax,8), %ymm5
        vmovupd         64(%rsi,%rax,8), %ymm6
        vmovupd         96(%rsi,%rax,8), %ymm7

        vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
        vmulpd          32(%rdx,%rax,8), %ymm5, %ymm5
        vmulpd          64(%rdx,%rax,8), %ymm6, %ymm6
        vmulpd          96(%rdx,%rax,8), %ymm7, %ymm7

        vaddpd          %ymm4, %ymm0, %ymm0
        vaddpd          %ymm5, %ymm1, %ymm1
        vaddpd          %ymm6, %ymm2, %ymm2
        vaddpd          %ymm7, %ymm3, %ymm3

        addq            $16, %rax
        cmpq            %rax, %rcx
        jge             .Lloop16

.Lreduce4:
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0

        movq            %rdi, %rcx
        subq            %rax, %rcx              /* remaining elements */

        cmpq            $4, %rcx
        jl              .Lhoriz

        .p2align 4
.Lloop4:
        vmovupd         (%rsi,%rax,8), %ymm4
        vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0
        addq            $4, %rax
        subq            $4, %rcx
        cmpq            $4, %rcx
        jge             .Lloop4

.Lhoriz:
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

        testq           %rcx, %rcx
        jle             .Ldone

        .p2align 4
.Lloop1:
        vmovsd          (%rsi,%rax,8), %xmm4
        vmulsd          (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd          %xmm4, %xmm0, %xmm0
        addq            $1, %rax
        subq            $1, %rcx
        jnz             .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section        .note.GNU-stack,"",@progbits
