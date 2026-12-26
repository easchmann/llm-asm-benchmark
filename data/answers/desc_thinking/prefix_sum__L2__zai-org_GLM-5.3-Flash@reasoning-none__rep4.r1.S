/*
 * prefix_sum(long n, const long *a, long *out)
 *
 * inclusive prefix sum: out[i] = a[0] + ... + a[i],  0 <= i < n
 *
 * System V AMD64 ABI: n = %rdi, a = %rsi, out = %rdx
 *
 * Strategy (AVX2, no AVX-512, no calls):
 *   - Process 4 elements per iteration.
 *       stage 1: t = x + perm(x)      -> lanes 1..3 hold x[j-1]+x[j]
 *                blend lane 0 <- x0   -> u = [x0, x0+x1, x1+x2, x2+x3]
 *       stage 2: s = u + perm(u)      -> lanes 2,3 hold x0..x2 / x0..x3
 *                                       (perm pulls u0,u1 into lanes 2,3)
 *                blend words 0-3 <- u -> y = [x0, x0+x1, x0+x1+x2, x0..x3]
 *       NOTE: u must stay live in its own register for this final blend;
 *       blending the scanned vector with itself would leave lanes 0,1
 *       contaminated (that was the previous bug).
 *   - A running carry (sum of all earlier blocks) is kept broadcast in
 *     %ymm4 and added once per block; the last lane of the finished
 *     block becomes the carry of the next block.
 *   - The 0..3 leftover elements (n & 3) are handled by a scalar loop.
 *
 * Lane traces for x = [x0 x1 x2 x3]:
 *   vpermq $0x93: [x3 x0 x1 x2]
 *   vpermq $0x4E: [u2 u3 u0 u1]
 *   vpermq $0xFF: all lanes = lane 3 (new carry)
 *   vpblendd $0x03: 32-bit words 0,1  (i.e. 64-bit lane 0) from x
 *   vpblendd $0x0F: 32-bit words 0..3 (i.e. 64-bit lanes 0,1) from u
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */

        mov     %rdi, %r8
        mov     %r8,  %rax
        and     $3,   %rax              /* %rax = n % 4  (tail count)     */
        shr     $2,   %r8               /* %r8 = n / 4   (full blocks)    */

        xor     %ecx, %ecx              /* %rcx = element index i         */
        vpxor   %ymm4, %ymm4, %ymm4     /* carry broadcast = 0            */

        test    %r8, %r8
        je      .Lvec_end

.Lvec_loop:
        vmovdqu   (%rsi,%rcx,8), %ymm0   /* x = [x0 x1 x2 x3] = a[i..i+3]  */

        vpermq    $0x93, %ymm0, %ymm1    /* [x3 x0 x1 x2]                  */
        vpaddq    %ymm1, %ymm0, %ymm1    /* [x0+x3, x0+x1, x1+x2, x2+x3]   */
        vpblendd  $0x03, %ymm0, %ymm1, %ymm1
                                         /* u = [x0, x0+x1, x1+x2, x2+x3]  */

        vpermq    $0x4E, %ymm1, %ymm2    /* [u2 u3 u0 u1]                  */
        vpaddq    %ymm2, %ymm1, %ymm2    /* [x0+x1+x2, tot, x0+x1+x2, tot] */
        vpblendd  $0x0F, %ymm1, %ymm2, %ymm2
                                         /* y = [x0, x0+x1, x0+x1+x2, tot] */

        vpaddq    %ymm4, %ymm2, %ymm2    /* add running carry              */
        vmovdqu   %ymm2, (%rdx,%rcx,8)   /* store out[i..i+3]              */
        vpermq    $0xFF, %ymm2, %ymm4    /* new carry = out[i+3] broadcast */

        add       $4, %rcx
        dec       %r8
        jne       .Lvec_loop

.Lvec_end:
        vpextrq   $0, %xmm4, %r9         /* scalar carry (0 if no blocks)  */
        test      %rax, %rax
        je        .Ldone
.Ltail_loop:
        add       (%rsi,%rcx,8), %r9     /* carry += a[i]                  */
        mov       %r9, (%rdx,%rcx,8)     /* out[i]  = carry                */
        inc       %rcx
        dec       %rax
        jne       .Ltail_loop
.Ldone:
        vzeroupper
        ret
        .size    prefix_sum, .-prefix_sum
