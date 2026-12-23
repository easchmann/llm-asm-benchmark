/* dot: double dot(long n, const double *x, const double *y)
 *
 * System V AMD64:  n -> rdi, x -> rsi, y -> rdx, result -> xmm0
 *
 * Strategy: sum 4 doubles at a time in ymm0 (AVX), reduce the 4 lanes to a
 * scalar, then add the remaining n % 4 products with scalar SSE instructions.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        movq    %rdi, %rax          /* rax = n                              */
        andq    $-4, %rax           /* rax = n & -4  (vector part length)   */
        xorl    %ecx, %ecx          /* i = 0                                */
        vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0.0 (four lanes)       */

        testq   %rax, %rax
        jz      .Lreduce            /* n < 4: no vector work                */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1        /* x[i..i+3]                    */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* * y[i..i+3]                  */
        vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate                   */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvec

.Lreduce:
        /* fold the four partial sums into the low double of xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0         /* xmm0[0] = sum of both lanes  */

        /* scalar tail for i = n & -3 ... n-1 (skipped when nothing left)   */
        .p2align 4
.Lscalar:
        cmpq    %rdi, %rcx
        jge     .Ldone
.Lscalar_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lscalar_loop

.Ldone:
        vzeroupper                  /* does not touch the low 128 bits      */
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
