/* ------------------------------------------------------------------
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * System V AMD64:  rdi = n, rsi = a, rdx = out
 *
 * The vector loop processes 4 elements (one 256-bit register) at a
 * time.  For   ymm0 = [x0 x1 x2 x3]   (lane0 = [x0 x1], lane1 = [x2 x3]):
 *
 *   s = ymm0 + pslldq(ymm0, 8)        = [x0, L, x2, M]   (L=x0+x1, M=x2+x3)
 *   l = vpermq($0x55, s)              = [L, L, L, L]     (broadcast lane-0 sum)
 *   c = vperm2i128($0x38, l, l)       = [0, 0, L, L]     (low lane zeroed)
 *   p = s + c                         = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *   p = p + T                         (T = running total, broadcast in ymm3)
 *   store p ,  T = p[3]
 *
 * The remaining n&3 elements are finished with scalar code using the
 * scalar copy of the running total.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no AVX-512), no other
 * function is called and no stack memory is touched.
 * ------------------------------------------------------------------ */

        .text
        .p2align 4

        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        testq   %rdi, %rdi
        jle     .Lexit

        /* ymm3 = running total T, broadcast over the four 64-bit lanes */
        vpxor   %ymm3, %ymm3, %ymm3

        /* r8 = n / 4 : number of 4-element vector chunks */
        movq    %rdi, %r8
        shrq    $2, %r8
        testq   %r8, %r8
        jz      .Ltail_init

        .p2align 4
.Lloop4:
        /* ---- s = [x0, L, x2, M] with L = x0+x1, M = x2+x3 ---- */
        vmovdqu     (%rsi), %ymm0               /* [x0  x1  x2  x3]      */
        vpslldq     $8, %ymm0, %ymm1            /* [ 0  x0   0  x2]      */
        vpaddq      %ymm1, %ymm0, %ymm1         /* [x0   L  x2   M]      */

        /* ---- cross-lane step: add L to both elements of the high lane ---- */
        vpermq      $0x55, %ymm1, %ymm2         /* [ L   L   L   L]      */
        vperm2i128  $0x38, %ymm2, %ymm2, %ymm2  /* [ 0   0   L   L]      */
        vpaddq      %ymm2, %ymm1, %ymm1         /* local inclusive scan  */

        /* ---- add running total, store, refresh running total ---- */
        vpaddq      %ymm3, %ymm1, %ymm1         /* + T                   */
        vmovdqu     %ymm1, (%rdx)               /* out[i..i+3]           */
        vpermq      $0xff, %ymm1, %ymm3         /* T = out[i+3]          */

        addq        $32, %rsi
        addq        $32, %rdx
        decq        %r8
        jnz         .Lloop4

.Ltail_init:
        /* scalar running total = sum of everything written so far */
        vmovq       %xmm3, %rax

        /* remaining elements: n & 3 */
        movq        %rdi, %r8
        andq        $3, %r8
        jz          .Lexit

        .p2align 4
.Ltail:
        addq        (%rsi), %rax
        movq        %rax, (%rdx)
        addq        $8, %rsi
        addq        $8, %rdx
        decq        %r8
        jnz         .Ltail

.Lexit:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
