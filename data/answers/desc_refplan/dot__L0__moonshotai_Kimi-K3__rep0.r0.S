/* double dot(long n, const double *x, const double *y)
 *
 * System V: n in rdi, x in rsi, y in rdx, result in xmm0.
 * Accumulates four partial sums in ymm0 (AVX, 4 doubles per
 * iteration), reduces them, then handles the tail with SSE.
 * Only caller-saved registers are used.
 */
    .text
    .globl dot
    .type dot, @function
dot:
    xorl    %ecx, %ecx              /* i = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n & -4 (multiple-of-4 bound) */

    /* vector loop: process 4 elements per iteration */
1:
    cmpq    %rax, %rcx              /* while (i < n4) */
    jge     2f
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] (unaligned ok) */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 /* * y[i..i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx
    jmp     1b

2:
    /* reduce ymm0's four partial sums into the low lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits of ymm0 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* lane0+lane2, lane1+lane3 */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 low = xmm0 high */
    vaddpd  %xmm1, %xmm0, %xmm0     /* low lane = full sum */

    /* scalar loop: tail elements i in [n4, n) */
3:
    cmpq    %rdi, %rcx              /* while (i < n) */
    jge     4f
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    jmp     3b

4:
    vzeroupper                      /* clear upper state, xmm0 preserved */
    ret
    .size dot, . - dot

    .section .note.GNU-stack,"",@progbits
