    .text

/* in-register prefix sum of one ymm (4 x long)
 * \s : input/output vector, \t : scratch, ymm15 must be zero
 *   v  = [v0, v1, v2, v3]
 *   p  = [v0, v0+v1, v2, v2+v3]
 *   r  = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
 */
    .macro INPREFIX s, t
    vpslldq  $8, \s, \t              /* [0, v0, 0, v2]        */
    vpaddq   \t, \s, \s              /* p                     */
    vpermq   $0x55, \s, \t           /* [p1, p1, p1, p1]      */
    vpblendd $0x0F, %ymm15, \t, \t   /* [0, 0, p1, p1]        */
    vpaddq   \t, \s, \s              /* r                     */
    .endm

    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone                   /* nothing to do (n >= 1 per contract) */

    xorl    %eax, %eax               /* running sum (scalar) */
    xorl    %ecx, %ecx               /* element index        */

    cmpq    $16, %rdi
    jl      .Ltail                   /* too small for the wide loop */

    vpxor   %xmm15, %xmm15, %xmm15   /* zero constant          */
    vpxor   %xmm14, %xmm14, %xmm14   /* carry, broadcast = 0   */

    movq    %rdi, %r8
    andq    $-16, %r8                /* number of elements done by main loop */

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vmovdqu 32(%rsi,%rcx,8), %ymm1
    vmovdqu 64(%rsi,%rcx,8), %ymm2
    vmovdqu 96(%rsi,%rcx,8), %ymm3

    INPREFIX %ymm0, %ymm4
    INPREFIX %ymm1, %ymm5
    INPREFIX %ymm2, %ymm6
    INPREFIX %ymm3, %ymm7

    /* block offsets: T0 = tot(v0), T1 = T0+tot(v1), ... (carry independent) */
    vpermq  $0xFF, %ymm0, %ymm8
    vpermq  $0xFF, %ymm1, %ymm9
    vpaddq  %ymm8,  %ymm9,  %ymm9
    vpermq  $0xFF, %ymm2, %ymm10
    vpaddq  %ymm9,  %ymm10, %ymm10
    vpermq  $0xFF, %ymm3, %ymm11
    vpaddq  %ymm10, %ymm11, %ymm11

    /* add block offsets, then the incoming carry */
    vpaddq  %ymm14, %ymm0, %ymm0
    vpaddq  %ymm8,  %ymm1, %ymm1
    vpaddq  %ymm14, %ymm1, %ymm1
    vpaddq  %ymm9,  %ymm2, %ymm2
    vpaddq  %ymm14, %ymm2, %ymm2
    vpaddq  %ymm10, %ymm3, %ymm3
    vpaddq  %ymm14, %ymm3, %ymm3

    vmovdqu %ymm0, (%rdx,%rcx,8)
    vmovdqu %ymm1, 32(%rdx,%rcx,8)
    vmovdqu %ymm2, 64(%rdx,%rcx,8)
    vmovdqu %ymm3, 96(%rdx,%rcx,8)

    /* the only loop-carried op: advance the carry by the 16-element total */
    vpaddq  %ymm11, %ymm14, %ymm14

    addq    $16, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

    vmovq   %xmm14, %rax             /* all lanes hold the running sum */
    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    .p2align 4
.Ls:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ls

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
