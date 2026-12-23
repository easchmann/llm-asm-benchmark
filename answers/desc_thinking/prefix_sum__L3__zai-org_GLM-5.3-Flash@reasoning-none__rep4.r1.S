/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * System V AMD64 ABI:  n = %rdi,  a = %rsi,  out = %rdx.
 *
 * The array is processed in blocks of 4 elements held in one 256-bit
 * register.  An inclusive scan within the block is built with two
 * VPERMQ shuffle + add steps; VPBLENDD restores the lanes whose
 * permute sources are garbage.  NOTE: the VPBLENDD mask selects
 * 32-bit DWORD lanes (bit k -> dword k), so qword 0  = dwords 0,1
 * (mask 0x03) and qwords 2,3 = dwords 4..7 (mask 0xf0).
 * A broadcast carry holds the sum of all previous blocks and is added
 * to every lane; the finished block's last lane becomes the next
 * carry.  Remaining 0..3 elements are handled with a scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4

prefix_sum:
        /* %r9 = number of complete 4-element blocks */
        mov     %rdi, %r9
        shr     $2, %r9

        xor     %r8d, %r8d              /* %r8 = byte offset into a[]/out[] */
        vpxor   %ymm3, %ymm3, %ymm3     /* carry (broadcast to all lanes) = 0 */

        test    %r9, %r9
        jz      .Ltail

.Lblock_loop:
        /* %ymm0 = [ a[i], a[i+1], a[i+2], a[i+3] ] */
        vmovdqu (%rsi,%r8), %ymm0

        /* scan step 1: ymm1 = [v0, v0, v1, v2], then add a[] */
        vpermq  $0x90, %ymm0, %ymm1     /* [v0, v0, v1, v2]                */
        vpaddq  %ymm0, %ymm1, %ymm1     /* [2v0, v0+v1, v1+v2, v2+v3]      */
        vpblendd $0x03, %ymm0, %ymm1, %ymm1
                                        /* qword0 from a[] ->              */
                                        /* s = [v0, v0+v1, v1+v2, v2+v3]   */

        /* scan step 2: ymm2 = [s0, s0, s0, s1], then add s */
        vpermq  $0x40, %ymm1, %ymm2     /* [s0, s0, s0, s1]                */
        vpaddq  %ymm1, %ymm2, %ymm2     /* [2v0, 2v0+v1, v0+v1+v2, total]  */
        vpblendd $0xf0, %ymm2, %ymm1, %ymm2
                                        /* keep qwords 2,3 of the sum,     */
                                        /* qwords 0,1 from s ->            */
                                        /* [v0,v0+v1,v0+v1+v2,v0+...+v3]   */

        /* add prefix sum of all preceding blocks to every lane */
        vpaddq  %ymm3, %ymm2, %ymm2

        /* store the 4 results and advance */
        vmovdqu %ymm2, (%rdx,%r8)
        add     $32, %r8

        /* new carry = last lane (already includes the old carry) */
        vpermq  $0xff, %ymm2, %ymm3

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
