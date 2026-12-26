/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * AVX (256-bit), no AVX-512, no calls.
 */
        .text
        .globl  dot
        .p2align 4
dot:
        /* %rax = n & -4 : number of elements handled by the vector loop */
        movq    %rdi, %rax
        andq    $-4, %rax

        /* clear the 4-lane accumulator */
        vxorpd  %ymm0, %ymm0, %ymm0

        xorl    %ecx, %ecx              /* i = 0 */
        testq   %rax, %rax
        je      .Lreduce

.Lvec_loop:
        vmovupd (%rsi,%rcx,8), %ymm1    /* x[i..i+3]              */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* x[i..i+3] * y[i..i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate (4 lanes)   */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec_loop

.Lreduce:
        /* fold upper 128 bits into lower 128 bits */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        /* fold the two remaining lanes */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* scalar tail: i = n & -4 ... n-1 ; skipped entirely when rax >= n */
.Ltail_loop:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .type   dot, @function
        .size   dot, .-dot
