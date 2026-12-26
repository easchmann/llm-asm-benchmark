/* double dot(long n, const double *x, const double *y)
 *
 * rdi = n, rsi = x, rdx = y; result returned in xmm0.
 * AVX (256-bit), 4 doubles per iteration, separate mul/add (no FMA).
 * rcx = index i, rax = n & -4, ymm0 = vector accumulator, ymm1 = temp.
 * Only caller-saved registers are used; nothing is saved.
 */
        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0   /* acc = 0 */
        xorl    %ecx, %ecx            /* i = 0 */
        movq    %rdi, %rax
        andq    $-4, %rax             /* rax = n & -4 (vector limit) */

        /* Vector loop: while (i < rax) process 4 doubles */
        cmpq    %rax, %rcx
        jge     .Lreduce
.Lvloop:
        vmovupd (%rsi,%rcx,8), %ymm1  /* load x[i..i+3] */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  /* *= y[i..i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0   /* acc += products */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvloop

.Lreduce:
        /* Sum the 4 lanes of ymm0 into the low lane of xmm0 */
        vextractf128 $1, %ymm0, %xmm1 /* xmm1 = high 128 bits */
        vaddpd  %xmm1, %xmm0, %xmm0   /* 2 lanes left */
        vunpckhpd %xmm0, %xmm0, %xmm1 /* xmm1 low = xmm0 lane 1 */
        vaddsd  %xmm1, %xmm0, %xmm0   /* low lane = sum */

        /* Scalar loop: while (i < n) add remaining elements */
        cmpq    %rdi, %rcx
        jge     .Ldone
.Lsloop:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lsloop

.Ldone:
        vzeroupper                    /* keeps xmm0 intact */
        ret                           /* result in xmm0 */
        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
