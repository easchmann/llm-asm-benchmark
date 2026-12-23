/* prefix_sum: inclusive prefix sum over an array of long (64-bit)
 *
 *   void prefix_sum(long n, const long *a, long *out)
 *     rdi = n, rsi = a, rdx = out
 *
 * Strategy: AVX2 main loop processing 8 elements (2 x ymm) per iteration.
 * Within each 256-bit vector the inclusive prefix is built with the usual
 * log2(4) = 2 shift-and-add steps (lane shifts done with vpermq + vpblendd
 * against a zero register).  The loop-carried dependency is only a single
 * vpaddq of the broadcast running total per 8 elements.
 * A scalar loop handles n < 8 and the remainder.
 *
 * No AVX-512 instructions are used.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum,@function
    .p2align 4
prefix_sum:
    xorl    %eax, %eax              /* i = 0                              */
    xorl    %r8d, %r8d              /* scalar running sum s = 0           */

    cmpq    $8, %rdi
    jl      .Ltail_check            /* too short for the vector loop      */

    vpxor   %xmm0, %xmm0, %xmm0     /* ymm0 = broadcast running sum (0)   */
    vpxor   %xmm1, %xmm1, %xmm1     /* ymm1 = zero                        */

    movq    %rdi, %rcx
    andq    $-8, %rcx               /* rcx = n & ~7  (vectorized count)   */

    .p2align 4
.Lloop:
    vmovdqu (%rsi,%rax,8), %ymm2            /* a[i+0 .. i+3] */
    vmovdqu 32(%rsi,%rax,8), %ymm3          /* a[i+4 .. i+7] */

    /* ---- inclusive prefix inside ymm2 ---- */
    vpermq      $0x90, %ymm2, %ymm4         /* [v0,v0,v1,v2] */
    vpblendd    $0x03, %ymm1, %ymm4, %ymm4  /* [ 0,v0,v1,v2] */
    vpaddq      %ymm4, %ymm2, %ymm2
    vpermq      $0x40, %ymm2, %ymm4         /* [w0,w0,w0,w1] */
    vpblendd    $0x0f, %ymm1, %ymm4, %ymm4  /* [ 0, 0,w0,w1] */
    vpaddq      %ymm4, %ymm2, %ymm2         /* prefix of first 4           */

    /* ---- inclusive prefix inside ymm3 ---- */
    vpermq      $0x90, %ymm3, %ymm5
    vpblendd    $0x03, %ymm1, %ymm5, %ymm5
    vpaddq      %ymm5, %ymm3, %ymm3
    vpermq      $0x40, %ymm3, %ymm5
    vpblendd    $0x0f, %ymm1, %ymm5, %ymm5
    vpaddq      %ymm5, %ymm3, %ymm3         /* prefix of second 4          */

    /* ---- chain the two halves (off the critical path) ---- */
    vpermq      $0xff, %ymm2, %ymm6         /* broadcast sum of first 4    */
    vpaddq      %ymm6, %ymm3, %ymm3
    vpermq      $0xff, %ymm3, %ymm7         /* broadcast sum of all 8      */

    /* ---- add the running total and store ---- */
    vpaddq      %ymm0, %ymm2, %ymm2
    vpaddq      %ymm0, %ymm3, %ymm3
    vmovdqu     %ymm2, (%rdx,%rax,8)
    vmovdqu     %ymm3, 32(%rdx,%rax,8)

    vpaddq      %ymm7, %ymm0, %ymm0         /* loop-carried update        */

    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lloop

    vmovq   %xmm0, %r8                      /* carry total into scalar s  */
    vzeroupper

.Ltail_check:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Ltail:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
