/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * System V AMD64 ABI:  n = %rdi,  a = %rsi,  out = %rdx.
 *
 * Algorithm:
 *   The array is processed in blocks of 4 elements.  A block is loaded
 *   into one 256-bit register (4 x 64-bit lanes) and an inclusive scan
 *   is done inside the block with two shuffle/add/blend steps
 *   (Hillis-Steele).  A carry holding the sum of all previous elements
 *   is broadcast and added to the block; the last lane of the finished
 *   block becomes the carry for the next block.  Remaining 1..3
 *   elements are handled scalar.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4

prefix_sum:
        /* %r9 = number of complete 4-element blocks */
        mov     %rdi, %r9
        shr     $2, %r9

        xor     %r8d, %r8d              /* %r8 = byte offset into a[] / out[] */
        vpxor   %ymm3, %ymm3, %ymm3     /* carry (broadcast to all lanes) = 0 */

        test    %r9, %r9
        jz      .Ltail

.Lblock_loop:
        /* %ymm0 = [ a[i], a[i+1], a[i+2], a[i+3] ] */
        vmovdqu (%rsi,%r8), %ymm0

        /* Inclusive scan, step 1: lane r += lane r-1, lane 0 restored */
        vpermq  $0x90, %ymm0, %ymm1     /* [v0, v0, v1, v2]                */
        vpaddq  %ymm0, %ymm1, %ymm1     /* [*,  v0+v1, v1+v2, v2+v3]       */
        vpblendd $0x01, %ymm0, %ymm1, %ymm1
                                        /* [v0, v0+v1, v1+v2, v2+v3]       */

        /* Inclusive scan, step 2: lane r += lane r-2, lanes 0,1 restored */
        vpermq  $0x40, %ymm1, %ymm2     /* [s0, s0, s0, s1]                */
        vpaddq  %ymm1, %ymm2, %ymm2     /* [*,  *,  v0+v1+v2, v0+v1+v2+v3] */
        vpblendd $0x0C, %ymm2, %ymm1, %ymm2
                                        /* [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3] */

        /* Add prefix sum of all preceding blocks to every lane */
        vpaddq  %ymm3, %ymm2, %ymm2

        /* Store the 4 results and advance */
        vmovdqu %ymm2, (%rdx,%r8)
        add     $32, %r8

        /* New carry = last lane (already includes the old carry) */
        vpermq  $0xFF, %ymm2, %ymm3

        dec     %r9
        jnz     .Lblock_loop

.Ltail:
        /* scalar running sum for the remaining 0..3 elements */
        vmovq   %xmm3, %rax
        and     $3, %edi
        jz      .Ldone
.Lscalar_loop:
        add     (%rsi,%r8), %rax        /* sum += a[i]   */
        mov     %rax, (%rdx,%r8)        /* out[i] = sum  */
        add     $8, %r8
        dec     %edi
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, . - prefix_sum

        .section .note.GNU-stack,"",@progbits
