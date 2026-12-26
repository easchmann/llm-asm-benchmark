/*
 * double dot(long n, const double *x, const double *y)
 *
 * x86-64, System V ABI, AT&T syntax, GNU assembler.
 * Uses AVX (256-bit) only, no FMA, no AVX-512, no external calls.
 *
 * Registers:
 *   rdi = n, rsi = x, rdx = y        (arguments)
 *   rcx = element index i
 *   rax = n & -4  (end of the vector part)
 *   ymm0 = 4-lane accumulator, ymm1/xmm1 = temporary
 * Result returned in xmm0.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        xorq    %rcx, %rcx              /* i = 0                          */
        movq    %rdi, %rax
        andq    $-4, %rax               /* vector end = n & ~3            */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0.0 (4 lanes)    */

        .p2align 4,,15
.Lvec:
        cmpq    %rax, %rcx
        jge     .Lreduce                /* done with 4-wide part          */
        vmovupd (%rsi,%rcx,8), %ymm1    /* x[i..i+3]                      */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Lvec

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1   /* hi 128 bits                    */
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2-lane sum                     */
        vpermilpd $1, %xmm0, %xmm1      /* swap the two doubles           */
        vaddsd  %xmm1, %xmm0, %xmm0     /* horizontal sum -> lane 0       */

        .p2align 4,,15
.Lscalar:
        cmpq    %rdi, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper                      /* clears ymm upper halves only;
                                           xmm0 (the result) is preserved */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
