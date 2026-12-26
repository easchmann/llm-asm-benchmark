/* prefix_sum: out[i] = a[0] + ... + a[i],  0 <= i < n
 *
 *   void prefix_sum(long n, const long *a, long *out);
 *
 *   %rdi = n, %rsi = a, %rdx = out   (System V AMD64)
 *
 * Algorithm: blocks of 4 elements are processed with AVX2.
 * For a block v = [v0,v1,v2,v3]:
 *      y = [  0,  0, v0, v1]            (zero filled shift left by 2 lanes)
 *      x = [  0, v0, v1, v2]            (zero filled shift left by 1 lane)
 *      s = v + x
 *      t = [  0,  0, s0, s1]
 *      p = s + t                        (block local inclusive prefix sum)
 *   and finally out = p + carry, where carry is a vector holding the running
 *   total of all previous elements in every lane; the new carry is simply
 *   broadcast(out[3]) with vpermq $0xFF.
 * Up to 3 leftover elements are finished by a scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .p2align 5
prefix_sum:
        movq    %rdi, %r9               /* r9  = n                     */
        andq    $3, %r9                 /* r9  = n & 3   (tail length) */
        shrq    $2, %rdi                /* rdi = n >> 2  (num blocks)  */

        vpxor   %ymm15, %ymm15, %ymm15  /* ymm15 = 0                   */
        vpxor   %ymm0,  %ymm0,  %ymm0   /* carry vector  = 0           */

        testq   %rdi, %rdi
        je      .Ltail

        .p2align 5
.Lvloop:
        # v = [v0, v1, v2, v3] = a[i .. i+3]
        vmovdqu         (%rsi), %ymm1

        # y = [ 0, 0, v0, v1]
        vperm2i128      $0x02, %ymm15, %ymm1, %ymm2

        # x = [ 0, v0, v1, v2]
        vpalignr        $8, %ymm2, %ymm1, %ymm3

        # s = v + x = [v0, v0+v1, v1+v2, v2+v3]
        vpaddq          %ymm3, %ymm1, %ymm4

        # t = [ 0, 0, s0, s1]
        vperm2i128      $0x02, %ymm15, %ymm4, %ymm5

        # p = s + t  (inclusive prefix sum inside the block)
        vpaddq          %ymm5, %ymm4, %ymm6

        # out[i..i+3] = p + carry
        vpaddq          %ymm0, %ymm6, %ymm7
        vmovdqu         %ymm7, (%rdx)

        # carry = broadcast(out[i+3]) = running total
        vpermq          $0xFF, %ymm7, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rdi
        jne     .Lvloop

.Ltail:
        testq   %r9, %r9
        je      .Ldone

        vmovq   %xmm0, %rax             /* scalar carry (all lanes equal) */
.Ltloop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
