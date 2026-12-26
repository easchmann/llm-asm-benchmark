/* ------------------------------------------------------------------
 * prefix_sum — inclusive prefix sum of 64-bit signed integers.
 *
 *   void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * System V x86-64 ABI (GNU as, AT&T syntax):
 *   rdi = n, rsi = a, rdx = out
 *
 * Strategy
 * --------
 * The loop works on 32-byte (4 x long) vectors.  For a vector
 *   ymm0 = [x0 x1 x2 x3]
 * the group-local inclusive prefixes are built with three ops:
 *
 *   ymm2 = pslldq(ymm0, 8)                 = [ 0 x0  0 x2]   (per 128-bit lane)
 *   ymm3 = ymm0 + ymm2                     = [x0 x0+x1 x2 x2+x3]
 *   ymm4 = permute2x128(ymm3, zero, low)   = [ 0  0  x0 x0+x1]
 *   ymm3 = ymm3 + ymm4                     = [x0 x0+x1 x0+x2 x0+x1+x2+x3]
 *
 * A running total is kept broadcast over the four lanes (ymm1) and is
 * added to the group result; afterwards it is refreshed with a vpermq
 * broadcast of the last lane of the result.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no AVX-512), no other
 * function is called and no stack frame is needed.
 * ------------------------------------------------------------------ */

        .text
        .p2align 4

        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        testq   %rdi, %rdi
        jle     .Lexit

        /* r8 = n / 8 -> number of iterations that move 64 bytes */
        movq    %rdi, %r8
        shrq    $3, %r8

        /* ymm1 = running total broadcast over all four 64-bit lanes */
        vpxor   %ymm1, %ymm1, %ymm1

        testq   %r8, %r8
        jz      .Lchunk4

        .p2align 4
.Lloop8:
        /* -------- elements 0..3 of this iteration -------- */
        vmovdqu     (%rsi), %ymm0               /* [x0 x1 x2 x3]            */
        vpslldq     $8, %ymm0, %ymm2            /* [ 0  x0  0  x2]          */
        vpaddq      %ymm2, %ymm0, %ymm3         /* [x0 x0+x1 x2 x2+x3]      */
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm4  /* [0 0 x0 x0+x1]           */
        vpaddq      %ymm4, %ymm3, %ymm3         /* local inclusive prefixes */
        vpaddq      %ymm1, %ymm3, %ymm3         /* + running total          */
        vmovdqu     %ymm3, (%rdx)
        vpermq      $0xff, %ymm3, %ymm1         /* new running total        */

        /* -------- elements 4..7 of this iteration -------- */
        vmovdqu     32(%rsi), %ymm0
        vpslldq     $8, %ymm0, %ymm2
        vpaddq      %ymm2, %ymm0, %ymm3
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm4
        vpaddq      %ymm4, %ymm3, %ymm3
        vpaddq      %ymm1, %ymm3, %ymm3
        vmovdqu     %ymm3, 32(%rdx)
        vpermq      $0xff, %ymm3, %ymm1

        addq        $64, %rsi
        addq        $64, %rdx
        decq        %r8
        jnz         .Lloop8

.Lchunk4:
        /* one more 32-byte chunk if (n >> 2) is odd */
        movq        %rdi, %r8
        shrq        $2, %r8
        andq        $1, %r8
        je          .Lscalar

        vmovdqu     (%rsi), %ymm0
        vpslldq     $8, %ymm0, %ymm2
        vpaddq      %ymm2, %ymm0, %ymm3
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm4
        vpaddq      %ymm4, %ymm3, %ymm3
        vpaddq      %ymm1, %ymm3, %ymm3
        vmovdqu     %ymm3, (%rdx)
        vpermq      $0xff, %ymm3, %ymm1

        addq        $32, %rsi
        addq        $32, %rdx

.Lscalar:
        /* scalar accumulator = sum of all elements written so far */
        vpermq      $0xff, %ymm1, %ymm1
        vmovq       %xmm1, %rax

        /* remaining elements: n & 3 */
        movq        %rdi, %r8
        andq        $3, %r8
        je          .Lexit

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
