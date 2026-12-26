/*
 * prefix_sum(long n, const long *a, long *out)
 *
 * inclusive prefix sum: out[i] = a[0] + ... + a[i],  0 <= i < n
 *
 * System V AMD64 ABI: n = %rdi, a = %rsi, out = %rdx
 *
 * Strategy (AVX2, no AVX-512, no calls):
 *   - Process 4 elements per iteration.  Within one ymm block the
 *     inclusive prefix is built with two vpermq/vpaddq combining steps:
 *         after step 1: lane j (j>=1) holds x[j-1]+x[j]
 *         after step 2: lane j (j>=2) holds the full block prefix
 *       the lanes not yet final are re-inserted with vpblendd.
 *   - A running carry (sum of all earlier blocks) is kept broadcast in
 *     %ymm4 and added once per block; the last lane of the finished
 *     block becomes the carry of the next block.
 *   - The 0..3 leftover elements (n & 3) are handled by a scalar loop.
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
        vpblendd  $0x03, %ymm0, %ymm1, %ymm1  /* 64-bit lane0 <- x0        */
        vmovdqa   %ymm1, %ymm2           /* u = partial prefix             */

        vpermq    $0x4E, %ymm1, %ymm1    /* [s2 s3 s0 s1]                  */
        vpaddq    %ymm1, %ymm2, %ymm2    /* lanes 2,3 = full block prefix  */
        vpblendd  $0x0F, %ymm2, %ymm2, %ymm2 /* bogus, keep symmetrical   */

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
