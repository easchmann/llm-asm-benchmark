/* prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = out.
 * GNU as, AT&T syntax, x86-64 Linux. Uses AVX/AVX2 only (no AVX-512).
 *
 * Algorithm: process a[0..n) as floor(n/4) blocks of 4 qwords in ymm
 * registers, then finish the leftover 1..3 elements scalar. The running
 * carry (sum of everything before the current block) is kept broadcast
 * in all lanes of %ymm2.
 *
 * In-block inclusive scan of x = [x0 x1 x2 x3] (two levels):
 *   step 1: t = vpslldq(x,8) = [ 0 x0 | 0 x2 ]
 *           y = x + t        = [ x0  s | x2  u ]      s=x0+x1, u=x2+x3
 *   step 2: t = [0 0 s s] (broadcast qword 1 of y, zero the low half)
 *           y = y + t        = [ x0  s  x2+s  u+s ]
 * finally  y += carry, store, and carry = lane3 of the stored block.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* %ymm3 = 0 : zero source for the blends */
        vpxor   %ymm3, %ymm3, %ymm3
        /* %ymm2 = running carry before current block (all lanes equal), starts at 0 */
        vpxor   %ymm2, %ymm2, %ymm2

        mov     %rdi, %rcx
        shr     $2, %rcx                /* number of full 4-element blocks */
        jrcxz   .Ltail                  /* n < 4 : skip vector part */

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm1           /* x = [x0 x1 x2 x3] */

        /* level 1: pairwise inclusive sums inside each 128-bit half */
        vpslldq $8, %ymm1, %ymm0        /* [  0 x0 |  0 x2 ] */
        vpaddq  %ymm0, %ymm1, %ymm1     /* [ x0  s | x2  u ]   s=x0+x1, u=x2+x3 */

        /* level 2: add the low half's total s to the high half */
        vpermq  $0x55, %ymm1, %ymm0     /* [ s s s s ] */
        vpblendd $0x0F, %ymm3, %ymm0, %ymm0   /* [ 0 0 s s ] */
        vpaddq  %ymm0, %ymm1, %ymm1     /* [ x0 s x2+s u+s ] = in-block prefix */

        /* add carry from all previous blocks and store */
        vpaddq  %ymm2, %ymm1, %ymm1
        vmovdqu %ymm1, (%rdx)

        /* new carry = last lane (= total sum up to end of this block) */
        vpermq  $0xFF, %ymm1, %ymm2

        add     $32, %rsi
        add     $32, %rdx
        dec     %rcx
        jnz     .Lvloop

.Ltail:
        /* scalar carry: all lanes of %ymm2 are identical */
        vextracti128 $0, %ymm2, %xmm0
        vmovq   %xmm0, %rax

        mov     %rdi, %r8
        and     $3, %r8                 /* leftover elements: 0..3 */
        jz      .Ldone

.Lsloop:
        add     (%rsi), %rax            /* acc += a[i] */
        mov     %rax, (%rdx)            /* out[i] = acc */
        add     $8, %rsi
        add     $8, %rdx
        dec     %r8
        jnz     .Lsloop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
