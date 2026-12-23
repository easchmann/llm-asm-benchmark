/*  void prefix_sum(long n, const long *a, long *out);
 *
 *  System V AMD64:  n   -> %rdi
 *                   a   -> %rsi
 *                   out -> %rdx
 *
 *  Computes the inclusive prefix sum of a[] into out[].
 *
 *  Strategy: a 256-bit (4 x 64-bit lanes) AVX2 local scan of every group of
 *  four vectors, plus a broadcast cross-group carry.  Each iteration consumes
 *  16 elements and 128 bytes of each array.  Any remaining elements (< 16)
 *  are finished with a small scalar loop that continues the running sum.
 */

        .text

/*  SCAN4  dst, bcast, tmp
 *
 *  Inclusive 4 x int64 prefix sum of the vector `dst` (in place).
 *  On exit `bcast` holds the broadcast of the total sum of the four original
 *  lanes of `dst`.  `tmp` is scratch.
 *
 *  dst = [a0, a1, a2, a3]
 *    t   = vpslldq(dst, 8)            = [  0,  a0,   0,  a2]
 *    s   = dst + t                    = [ a0, a0+a1, a2, a2+a3]
 *    b1  = broadcast(s[1])            = [a0+a1, ... ]
 *    b1  = [0, 0, a0+a1, a0+a1]
 *    dst = s + b1                     = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
 *    bcast = broadcast(dst[3])        = [total, total, total, total]
 */
        .macro  SCAN4 dst, bcast, tmp
        vpslldq     $8, \dst, \tmp
        vpaddq      \dst, \tmp, \dst
        vpermq      $0x55, \dst, \bcast
        vperm2i128  $0x08, \bcast, \bcast, \bcast
        vpaddq      \bcast, \dst, \dst
        vpermq      $0xFF, \dst, \bcast
        .endm

        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* running carry before the current group, broadcast in all lanes */
        vpxor   %ymm15, %ymm15, %ymm15

        movq    %rdi, %rcx
        shrq    $4, %rcx                    /* full 16-element groups          */
        movq    %rdi, %r10
        andq    $15, %r10                   /* trailing elements (< 16)        */

        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lloop16:
        vmovdqu (%rsi),      %ymm0
        vmovdqu 32(%rsi),    %ymm1
        vmovdqu 64(%rsi),    %ymm2
        vmovdqu 96(%rsi),    %ymm3
        addq    $128, %rsi

        /* local inclusive scans and per-vector totals (broadcast) */
        SCAN4   %ymm0, %ymm4, %ymm8        /* s0, b0                           */
        SCAN4   %ymm1, %ymm5, %ymm8        /* s1, b1                           */
        SCAN4   %ymm2, %ymm6, %ymm8        /* s2, b2                           */
        SCAN4   %ymm3, %ymm7, %ymm8        /* s3, b3                           */

        /* cross-group offsets; ymm4..ymm7 become the cumulative offsets */
        vpaddq  %ymm15, %ymm4, %ymm4       /* c + t0                            */
        vpaddq  %ymm15, %ymm0, %ymm0       /* out[0..3]                         */
        vpaddq  %ymm4,  %ymm1, %ymm1       /* out[4..7]                         */
        vpaddq  %ymm4,  %ymm5, %ymm5       /* c + t0 + t1                       */
        vpaddq  %ymm5,  %ymm2, %ymm2       /* out[8..11]                        */
        vpaddq  %ymm5,  %ymm6, %ymm6       /* c + t0 + t1 + t2                  */
        vpaddq  %ymm6,  %ymm3, %ymm3       /* out[12..15]                       */
        vpaddq  %ymm6,  %ymm7, %ymm15      /* new carry = c + t0+t1+t2+t3       */

        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)
        vmovdqu %ymm2, 64(%rdx)
        vmovdqu %ymm3, 96(%rdx)
        addq    $128, %rdx

        decq    %rcx
        jnz     .Lloop16

        .p2align 4
.Ltail:
        testq   %r10, %r10
        je      .Ldone
        vmovq   %xmm15, %rax                /* scalar carry                       */
.Ltail_loop:
        movq    (%rsi), %r8
        addq    %r8, %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r10
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum
