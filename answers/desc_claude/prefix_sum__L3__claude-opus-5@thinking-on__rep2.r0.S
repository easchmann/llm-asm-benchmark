/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 * n   -> %rdi
 * a   -> %rsi
 * out -> %rdx
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i]
 *
 * Main loop processes 8 elements (two ymm vectors) per iteration.
 * In-vector prefix sums are computed with a shift/add network; the
 * carried running total is kept broadcast in %ymm4 so that the
 * loop-carried dependency is only vpaddq + vpermq per 8 elements.
 */
    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax                  /* i = 0 */
    xorl    %r8d, %r8d                  /* scalar running sum = 0 */

    cmpq    $8, %rdi
    jl      .Ltail_check

    vpxor   %xmm3, %xmm3, %xmm3         /* all-zero vector */
    vpxor   %xmm4, %xmm4, %xmm4         /* running total, broadcast */
    movq    %rdi, %rcx
    andq    $-8, %rcx                   /* number of vectorized elements */

    .p2align 4
.Lvec:
    vmovdqu (%rsi,%rax,8), %ymm0        /* a[i+0 .. i+3] */
    vmovdqu 32(%rsi,%rax,8), %ymm1      /* a[i+4 .. i+7] */

    /* ---- local prefix sum of ymm0 ---- */
    vpslldq $8, %ymm0, %ymm2            /* per 128-bit lane: [0,x0] , [0,x2] */
    vpaddq  %ymm2, %ymm0, %ymm0         /* [x0, x0+x1, x2, x2+x3] */
    vpermq  $0x55, %ymm0, %ymm2         /* broadcast element 1 (x0+x1) */
    vpblendd $0x0F, %ymm3, %ymm2, %ymm2 /* zero the low 128 bits */
    vpaddq  %ymm2, %ymm0, %ymm0         /* full 4-wide prefix sum */

    /* ---- local prefix sum of ymm1 ---- */
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vpermq  $0x55, %ymm1, %ymm2
    vpblendd $0x0F, %ymm3, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    /* ---- add total of first block to second block ---- */
    vpermq  $0xFF, %ymm0, %ymm2         /* broadcast sum of 4 low elements */
    vpaddq  %ymm2, %ymm1, %ymm1

    /* ---- add carried running total and store ---- */
    vpaddq  %ymm4, %ymm0, %ymm0
    vpaddq  %ymm4, %ymm1, %ymm1
    vmovdqu %ymm0, (%rdx,%rax,8)
    vmovdqu %ymm1, 32(%rdx,%rax,8)

    vpermq  $0xFF, %ymm1, %ymm4         /* new running total (broadcast) */

    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lvec

    vmovq   %xmm4, %r8                  /* carry running total to scalar */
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
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
