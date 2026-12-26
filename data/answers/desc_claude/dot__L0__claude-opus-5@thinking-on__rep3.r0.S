/* dot product: double dot(long n, const double *x, const double *y)
 * SysV x86-64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0
 * call-id: 490759
 */
        .text
        .globl  dot
        .type   dot, @function
dot:
        /* zero the four vector accumulators (also clears upper 128 bits) */
        vxorpd          %xmm0, %xmm0, %xmm0
        vxorpd          %xmm1, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vxorpd          %xmm3, %xmm3, %xmm3

        xorl            %eax, %eax              /* i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        leaq            -15(%rdi), %r8          /* limit = n - 15 */
        cmpq            %r8, %rax
        jge             .Lhead4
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
        cmpq            %r8, %rax
        jl              .Lloop16

        /* ---- 4 doubles per iteration ---- */
.Lhead4:
        leaq            -3(%rdi), %r8           /* limit = n - 3 */
        cmpq            %r8, %rax
        jge             .Lreduce
        .p2align 4
.Lloop4:
        vmovupd         (%rsi,%rax,8), %ymm4
        vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0
        addq            $4, %rax
        cmpq            %r8, %rax
        jl              .Lloop4

        /* ---- horizontal reduction of the accumulators ---- */
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

        /* ---- scalar tail ---- */
        cmpq            %rdi, %rax
        jge             .Ldone
        .p2align 4
.Lloop1:
        vmovsd          (%rsi,%rax,8), %xmm1
        vmulsd          (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        addq            $1, %rax
        cmpq            %rdi, %rax
        jl              .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot
        .section        .note.GNU-stack,"",@progbits
