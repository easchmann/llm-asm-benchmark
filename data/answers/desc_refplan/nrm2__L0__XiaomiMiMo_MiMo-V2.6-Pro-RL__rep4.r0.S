/*
 * double nrm2(long n, const double *x)
 *
 * System V AMD64: n in rdi, x in rsi, result returned in xmm0.
 * Computes s = sum(x[i]*x[i]) and returns sqrt(s).
 * Uses AVX (256-bit) for the bulk, scalar SSE2/AVX for the tail.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .align  16
nrm2:
        vpxor   %ymm0, %ymm0, %ymm0         /* vector accumulator = 0      */
        xorl    %ecx, %ecx                  /* i = 0                       */
        movq    %rdi, %rax
        andq    $-4, %rax                   /* limit = n & ~3              */

        testq   %rax, %rax
        je      .Lreduce                    /* fewer than 4 elements       */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1        /* x[i..i+3]                   */
        vmulpd  %ymm1, %ymm1, %ymm1         /* squares                     */
        vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate                  */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

.Lreduce:
        /* horizontal sum of the four lanes of ymm0 -> low lane of xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0         /* two partial sums            */
        vshufpd $1, %xmm0, %xmm0, %xmm1     /* swap the two lanes          */
        vaddsd  %xmm1, %xmm0, %xmm0         /* full sum in lane 0          */

        /* scalar tail: i = n & 3 .. n-1 */
        cmpq    %rdi, %rcx
        jae     .Ldone
        .p2align 4
.Lscalar:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
