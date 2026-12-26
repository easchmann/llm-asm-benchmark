/* call-id: 949627 */
/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Inclusive prefix sum of 64-bit signed integers:
 *     out[i] = a[0] + a[1] + ... + a[i],   i = 0 .. n-1
 *
 * System V AMD64 ABI:   n -> %rdi,  a -> %rsi,  out -> %rdx
 * Returns void; only caller-saved registers are used; no stack, no calls.
 *
 * Algorithm (AVX2, 8 elements per iteration = 2 blocks of 4 lanes):
 *   Each 4-lane block is scanned with two Hillis-Steele steps:
 *       y = x + [0, x0, x1, x2]      (vpermq rotate + vpblendd zeroing lane 0)
 *       z = y + [0, 0, y0, y1]       (vperm2i128 copies y's low 128 bits high)
 *   The running sum "carry" of all elements before the current block is kept
 *   broadcast in %ymm1 (starts at 0), is added to every block before it is
 *   stored, and is refreshed from the just-stored block's last lane with
 *   vpermq $0xFF.  The final (n & 7) elements are finished with a small
 *   scalar loop; the carry leaves the vector domain via vmovq (lane 0 of
 *   the broadcast %ymm1).  All adds wrap modulo 2^64 (two's complement).
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */

        movq    %rdi, %r9
        andq    $-8, %r9                /* elements covered by the vector loop: n & ~7 */
        xorl    %ecx, %ecx              /* %rcx = element index, advanced by 8 */

        vpxor   %ymm0, %ymm0, %ymm0     /* zero source for vpblendd */
        vpxor   %ymm1, %ymm1, %ymm1     /* carry before current block = 0 */

        testq   %r9, %r9
        je      .Lscalar                /* n < 8: scalar path only */

.Lvloop:                                /* %rcx = index of the pair's first element */
        vmovdqu (%rsi,%rcx,8), %ymm2    /* x  = a[idx .. idx+3]   */
        vmovdqu 32(%rsi,%rcx,8), %ymm5  /* x' = a[idx+4 .. idx+7] */

        /* step 1: y = x + [0, x0, x1, x2] */
        vpermq  $0x93, %ymm2, %ymm3     /* rotate: [x3, x0, x1, x2] */
        vpermq  $0x93, %ymm5, %ymm6     /* rotate: [x7, x4, x5, x6] */
        vpblendd $0x01, %ymm0, %ymm3, %ymm3   /* [ 0, x0, x1, x2] */
        vpblendd $0x01, %ymm0, %ymm6, %ymm6   /* [ 0, x4, x5, x6] */
        vpaddq  %ymm3, %ymm2, %ymm3     /* y  = [x0, x0+x1, x1+x2, x2+x3] */
        vpaddq  %ymm6, %ymm5, %ymm6     /* y' = [x4, x4+x5, x5+x6, x6+x7] */

        /* step 2: z = y + [0, 0, y0, y1]  => complete block scan */
        vperm2i128 $0x02, %ymm3, %ymm3, %ymm4   /* [0,   0,   y0,  y1] */
        vperm2i128 $0x02, %ymm6, %ymm6, %ymm7   /* [0,   0,   y4,  y5] */
        vpaddq  %ymm4, %ymm3, %ymm3     /* z  = [x0, x0+x1, x0+x1+x2, S] */
        vpaddq  %ymm7, %ymm6, %ymm6     /* z' = [x4, x4+x5, x4+x5+x6, S'] */

        /* add the carry of all previous elements, store, advance carry */
        vpaddq  %ymm1, %ymm3, %ymm3     /* out[idx .. idx+3] */
        vmovdqu %ymm3, (%rdx,%rcx,8)
        vpermq  $0xFF, %ymm3, %ymm1     /* carry = broadcast(out[idx+3]) */
        vpaddq  %ymm1, %ymm6, %ymm3     /* out[idx+4 .. idx+7] */
        vmovdqu %ymm3, 32(%rdx,%rcx,8)
        vpermq  $0xFF, %ymm3, %ymm1     /* carry = broadcast(out[idx+7]) */

        addq    $8, %rcx
        cmpq    %r9, %rcx
        jne     .Lvloop

.Lscalar:                               /* %rcx == %r9 == (n & ~7) on both entry paths */
        leaq    (%rsi,%rcx,8), %rsi     /* a   += (n & ~7) elements */
        leaq    (%rdx,%rcx,8), %rdx     /* out += (n & ~7) elements */
        vmovq   %xmm1, %rax             /* running carry out of the vector domain */
        movl    %edi, %ecx
        andl    $7, %ecx                /* leftover element count, 0..7 */
        testq   %rcx, %rcx
        je      .Ldone
.Ltail:
        addq    (%rsi), %rax            /* carry += a[i] */
        movq    %rax, (%rdx)            /* out[i] = carry */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Ltail
.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
