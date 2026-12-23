/* prefix_sum: out[i] = a[0] + a[1] + ... + a[i]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * AVX2 implementation: in-register prefix sum over blocks of 4 qwords,
 * plus a running total kept broadcast in a vector register.  The loop
 * carried dependency is a single vpaddq (1 cycle per 4 elements).
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0 : nothing to do */

    xorl    %eax, %eax              /* rax = running sum (scalar) */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = number of elements done by SIMD */
    jz      .Ltail                  /* n < 4 -> scalar only */

    vpxor   %xmm3, %xmm3, %xmm3     /* ymm3 = running total (broadcast) */
    vpxor   %xmm4, %xmm4, %xmm4     /* ymm4 = zero */
    xorl    %r8d, %r8d              /* r8 = index */

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%r8,8), %ymm0     /* [a0,a1,a2,a3] */

    /* shift up by one qword (zero fill) and add */
    vpermq   $0x90, %ymm0, %ymm1    /* [a0,a0,a1,a2] */
    vpblendd $0x03, %ymm4, %ymm1, %ymm1  /* [0 ,a0,a1,a2] */
    vpaddq   %ymm1, %ymm0, %ymm0    /* [a0,a0+a1,a1+a2,a2+a3] */

    /* shift up by two qwords (zero fill) and add */
    vpermq   $0x40, %ymm0, %ymm1    /* lanes: [x0,x0,x0,x1] */
    vpblendd $0x0F, %ymm4, %ymm1, %ymm1  /* [0,0,x0,x1] */
    vpaddq   %ymm1, %ymm0, %ymm0    /* full prefix sum of the block */

    /* broadcast block total (independent of running total) */
    vpermq   $0xFF, %ymm0, %ymm2

    vpaddq   %ymm3, %ymm0, %ymm1    /* add running total */
    vmovdqu  %ymm1, (%rdx,%r8,8)
    vpaddq   %ymm3, %ymm2, %ymm3    /* update running total */

    addq    $4, %r8
    cmpq    %rcx, %r8
    jb      .Lvec

    vmovq   %xmm3, %rax             /* carry running sum into scalar */
    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Ltail_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
