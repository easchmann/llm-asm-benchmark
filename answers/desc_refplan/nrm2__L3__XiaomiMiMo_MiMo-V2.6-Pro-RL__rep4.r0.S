/*
 * double nrm2(long n, const double *x)
 *
 * System V AMD64 ABI:  n in rdi, x in rsi, result in xmm0.
 * Uses AVX (256-bit) only; no calls, no callee-saved registers touched.
 *
 * Plan: accumulate the sum of squares in ymm0 over groups of 4 elements,
 * reduce the four lanes into the low lane of xmm0, add the remaining
 * scalar tail elements, then take the scalar square root.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        vxorpd  %ymm0, %ymm0, %ymm0        /* sum-of-squares accumulator   */

        movq    %rdi, %rax                 /* rax = n & ~3  (vector extent)*/
        andq    $-4, %rax
        xorl    %ecx, %ecx                 /* i = 0                        */

        testq   %rax, %rax
        je      .Lscalar                   /* n < 4: only the tail runs    */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1       /* x[i..i+3] (unaligned)        */
        vmulpd  %ymm1, %ymm1, %ymm1        /* squares                      */
        vaddpd  %ymm1, %ymm0, %ymm0        /* accumulate                   */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

        /* reduce the 4 lanes of ymm0 into the low lane of xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0        /* [a0+a2, a1+a3, ...]          */
        vunpckhpd %xmm0, %xmm0, %xmm1      /* xmm1 = [a1+a3, a1+a3]        */
        vaddsd  %xmm1, %xmm0, %xmm0        /* low lane = total of 4 lanes  */

        /* scalar tail: i = n & 3 elements left (i runs from n&-3 to n)   */
.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        jmp     .Lscalar

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
