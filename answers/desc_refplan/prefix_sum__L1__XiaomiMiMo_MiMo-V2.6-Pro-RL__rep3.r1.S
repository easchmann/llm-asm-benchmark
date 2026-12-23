/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  n -> rdi, a -> rsi, out -> rdx
 *
 * out[i] = a[0] + a[1] + ... + a[i]   (inclusive prefix sum, wraps mod 2^64)
 *
 * The bulk of n & ~7 elements is processed with AVX2, 8 elements per
 * iteration (two blocks of 4 lanes).  Within one block of 4 lanes:
 *
 *   x  = [x0, x1, x2, x3]
 *   x += [x0, x0, x1, x2] & [0,-1,-1,-1]  ->  [x0, x0+x1, x1+x2, x2+x3]
 *   x += [y0, y0, y0, y1] & [0, 0,-1,-1]  ->  [x0, s1, s2, s3]
 *   x += broadcast(carry)                 ->  required outputs
 *
 * Order matters: the carry is added AFTER the intra-block scan.  Adding it
 * before would give lane k the carry k+1 times.  The new carry is the
 * broadcast of the last lane (total sum through the block).
 *
 * The remaining n & 7 tail elements are done with a scalar loop that
 * continues from that carry.  Nothing is called, nothing is saved.
 */

    .text

    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx
    andq    $7, %rcx              /* rcx = n & 7  -> scalar tail count      */
    movq    %rdi, %r8
    subq    %rcx, %r8             /* r8  = n & ~7 -> bulk element count     */
    leaq    (%rsi,%r8,8), %r8     /* r8  = end pointer of the bulk run      */

    xorl    %eax, %eax            /* rax = running sum (zero so far)        */

    cmpq    %r8, %rsi
    jae     .Lscalar              /* no bulk elements: scalar path only     */

    /* ymm1 = broadcast of the running sum carried into the next block */
    vpxor   %ymm1, %ymm1, %ymm1

    .p2align 4
.Lvecloop:
    /* ---- block of 4 elements: (%rsi) -> (%rdx) ---- */
    vmovdqu  (%rsi), %ymm0                       /* x = [x0,x1,x2,x3]       */
    vpermq   $0x90, %ymm0, %ymm2                 /* [x0,x0,x1,x2]           */
    vpand    .Lmask1(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0                 /* [x0,x0+x1,x1+x2,x2+x3]  */
    vpermq   $0x40, %ymm0, %ymm2                 /* [y0,y0,y0,y1]           */
    vpand    .Lmask2(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0                 /* [x0,s1,s2,s3] of block  */
    vpaddq   %ymm1, %ymm0, %ymm0                 /* + carry (once per lane) */
    vmovdqu  %ymm0, (%rdx)
    vpermq   $0xFF, %ymm0, %ymm1                 /* carry = sum through blk */

    /* ---- block of 4 elements: 32(%rsi) -> 32(%rdx) ---- */
    vmovdqu  32(%rsi), %ymm0
    vpermq   $0x90, %ymm0, %ymm2
    vpand    .Lmask1(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0
    vpermq   $0x40, %ymm0, %ymm2
    vpand    .Lmask2(%rip), %ymm2, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0
    vpaddq   %ymm1, %ymm0, %ymm0
    vmovdqu  %ymm0, 32(%rdx)
    vpermq   $0xFF, %ymm0, %ymm1

    addq     $64, %rsi
    addq     $64, %rdx
    cmpq     %r8, %rsi
    jb       .Lvecloop

    vmovq    %xmm1, %rax          /* carry down into the scalar tail        */
    vzeroupper

.Lscalar:
    testq    %rcx, %rcx
    jz       .Ldone

.Lscalarloop:
    addq     (%rsi), %rax
    movq     %rax, (%rdx)
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    jnz      .Lscalarloop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum


    .section .rodata

    .p2align 5
.Lmask1:                              /* lane mask [0, -1, -1, -1] */
    .quad 0, -1, -1, -1

    .p2align 5
.Lmask2:                              /* lane mask [0,  0, -1, -1] */
    .quad 0, 0, -1, -1
