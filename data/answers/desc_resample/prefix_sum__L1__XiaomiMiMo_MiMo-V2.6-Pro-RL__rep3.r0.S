/* ---------------------------------------------------------------------------
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for i = 0 .. n-1
 *
 * System V AMD64:  rdi = n,  rsi = a,  rdx = out   (n >= 1)
 *
 * Implementation: inclusive scan of groups of four 64-bit elements with
 * AVX2; the running total is carried between groups in a vector register
 * (kept in both qwords of an xmm register, so that no GP extraction is
 * needed).
 *
 * Scan of one group [a0 a1 a2 a3], no carry:
 *
 *   b = a + (a rotated right one lane, with lane 0 zeroed)
 *     = [a0, a0+a1, a1+a2, a2+a3]
 *
 *   c = b + (b rotated right two lanes, with lanes 0 and 1 zeroed)
 *     = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
 *
 *   res = c + broadcast(s)          -- s = running total so far
 *
 *   s = res.lane3
 * ---------------------------------------------------------------------------
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        vpxor   %xmm9, %xmm9, %xmm9           /* xmm9 = [s, s], s = 0 */

        movq    %rdi, %rcx
        shrq    $2, %rcx                      /* full groups of four */
        je      .Ltail

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0                 /* ymm0 = [a0 a1 a2 a3] */

        /* step 1: add every lane to its left neighbour */
        vpermq  $0x93, %ymm0, %ymm1           /* [a3 a0 a1 a2] */
        vpand   .Lmask1(%rip), %ymm1, %ymm1   /* [ 0 a0 a1 a2] */
        vpaddq  %ymm1, %ymm0, %ymm0          /* [a0, a0+a1, a1+a2, a2+a3] */

        /* step 2: add the sum of the two left lanes */
        vpermq  $0x4E, %ymm0, %ymm1           /* rotate right two lanes */
        vpand   .Lmask2(%rip), %ymm1, %ymm1   /* keep lanes 2 and 3 */
        vpaddq  %ymm1, %ymm0, %ymm0           /* inclusive scan of the group */

        /* step 3: add the running total carried from earlier groups */
        vpbroadcastq %xmm9, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx)

        /* new running total = last element of the group */
        vextracti128 $1, %ymm0, %xmm1         /* xmm1 = [p2, p3] */
        vpshufd $0xEE, %xmm1, %xmm9           /* xmm9 = [p3, p3] */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop

        /* one to three elements left over */
.Ltail:
        andq    $3, %rdi
        je      .Ldone

.Ltail_loop:
        movq    (%rsi), %xmm0                 /* [a[i], 0] */
        vpaddq  %xmm0, %xmm9, %xmm9           /* [s+a[i], s+a[i]] */
        movq    %xmm9, (%rdx)                 /* out[i] = s */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 5
.Lmask1:                                /* keep lanes 1..3, drop lane 0 */
        .quad   0, -1, -1, -1
.Lmask2:                                /* keep lanes 2..3, drop lanes 0..1 */
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
