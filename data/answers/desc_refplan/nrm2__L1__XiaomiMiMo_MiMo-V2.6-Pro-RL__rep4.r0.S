/* nrm2(long n, const double *x) — Euclidean norm, x86-64 AVX, System V ABI */
        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* rdi = n, rsi = x, result in xmm0 */
        vpxor   %ymm0, %ymm0, %ymm0        /* clear 4-lane accumulator        */

        movq    %rdi, %rdx                 /* rdx = n (loop bound)            */
        movq    %rdi, %rax                 /* rax = n & ~3 (vector limit)     */
        andq    $-4, %rax
        xorl    %ecx, %ecx                 /* i = 0                           */
        jmp     .Lvec_test

.Lvec_loop:
        vmovupd (%rsi,%rcx,8), %ymm1       /* load 4 unaligned doubles        */
        vmulpd  %ymm1, %ymm1, %ymm1        /* x[i..i+3]^2                     */
        vaddpd  %ymm1, %ymm0, %ymm0        /* accumulate                      */
        addq    $4, %rcx

.Lvec_test:
        cmpq    %rax, %rcx
        jb      .Lvec_loop

        /* horizontal reduction of ymm0 into the low lane of xmm0 */
        vextractf128 $1, %ymm0, %xmm1      /* xmm1 = upper 128 bits           */
        vaddpd  %xmm1, %xmm0, %xmm0        /* two lane sums                   */
        vpermilpd $1, %xmm0, %xmm1         /* swap the two lanes              */
        vaddpd  %xmm1, %xmm0, %xmm0        /* low lane = total sum of squares */
        /* both lanes of xmm0 now hold the same value */

        jmp     .Lsca_test

.Lsca_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1       /* tail element                    */
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0        /* scalar accumulate on low lane   */
        addq    $1, %rcx

.Lsca_test:
        cmpq    %rdx, %rcx
        jb      .Lsca_loop

        vsqrtsd %xmm0, %xmm0, %xmm0        /* sqrt of the low lane            */
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
