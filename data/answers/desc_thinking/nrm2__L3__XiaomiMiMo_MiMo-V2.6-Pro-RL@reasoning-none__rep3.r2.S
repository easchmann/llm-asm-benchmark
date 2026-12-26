   .text
   .globl nrm2
   .type nrm2, @function
nrm2:
   /* rsi = x, rdi = n */

   vxorpd %ymm10, %ymm10, %ymm10   /* accumulator A */
   vxorpd %ymm11, %ymm11, %ymm11   /* accumulator B */
   vxorpd %ymm12, %ymm12, %ymm12   /* accumulator C */
   vxorpd %ymm13, %ymm13, %ymm13   /* accumulator D */

   /* main loop: 16 doubles per iteration */
   movq %rdi, %rcx
   shrq $4, %rcx
   jz .Lafter

   xorq %r9, %r9
.Lloop:
   vmovupd (%rsi,%r9,8), %ymm1
   vmovupd 32(%rsi,%r9,8), %ymm2
   vmovupd 64(%rsi,%r9,8), %ymm3
   vmovupd 96(%rsi,%r9,8), %ymm4
   vmulpd %ymm1, %ymm1, %ymm1
   vmulpd %ymm2, %ymm2, %ymm2
   vmulpd %ymm3, %ymm3, %ymm3
   vmulpd %ymm4, %ymm4, %ymm4
   vaddpd %ymm1, %ymm10, %ymm10
   vaddpd %ymm2, %ymm11, %ymm11
   vaddpd %ymm3, %ymm12, %ymm12
   vaddpd %ymm4, %ymm13, %ymm13
   addq $16, %r9
   subq $1, %rcx
   jnz .Lloop

.Lafter:
   /* combine the four AVX accumulators */
   vaddpd %ymm11, %ymm10, %ymm10
   vaddpd %ymm13, %ymm12, %ymm12
   vaddpd %ymm12, %ymm10, %ymm10

   /* zero out xmm15 - we'll accumulate the tail here */
   vxorpd %xmm15, %xmm15, %xmm15

   /* count how many elements we've already processed */
   movq %rdi, %rcx
   shrq $4, %rcx
   shlq $4, %rcx          /* rcx = 16 * (n / 16) */
   /* r9 already holds that same value */
   /* remaining = n - r9 */
   movq %rdi, %r8
   subq %r9, %r8
   /* r8 = number of remaining elements (0..15) */

   /* handle 8 doubles */
   cmpq $8, %r8
   jb .Ltail4
   vmovupd (%rsi,%r9,8), %ymm1
   vmulpd %ymm1, %ymm1, %ymm1
   vaddpd %ymm1, %ymm10, %ymm10
   addq $8, %r9
   subq $8, %r8

.Ltail4:
   /* handle 4 doubles */
   cmpq $4, %r8
   jb .Ltail1
   vmovupd (%rsi,%r9,8), %xmm1
   vmulpd %xmm1, %xmm1, %xmm1
   vaddpd %xmm1, %xmm15, %xmm15
   addq $4, %r9
   subq $4, %r8

.Ltail1:
   testq %r8, %r8
   jz .Ldone

.Ltail1loop:
   vmovsd (%rsi,%r9,8), %xmm1
   vmulsd %xmm1, %xmm1, %xmm1
   vaddsd %xmm1, %xmm15, %xmm15
   addq $1, %r9
   subq $1, %r8
   jnz .Ltail1loop

.Ldone:
   /* fold xmm15 (tail4 sums) into xmm15 lane 0 */
   vaddpd %xmm15, %xmm15, %xmm14   /* keep xmm15 pair sum later */
   /* Actually: horizontal sum of xmm15 */
   vmovhlps %xmm15, %xmm15, %xmm14
   vaddsd %xmm14, %xmm15, %xmm15

   /* horizontal sum of ymm10 */
   vextracti128 $1, %ymm10, %xmm1
   vaddpd %xmm1, %xmm10, %xmm10
   vmovhlps %xmm10, %xmm10, %xmm1
   vaddsd %xmm1, %xmm10, %xmm10

   /* add tail sum (xmm15 lane 0) */
   vaddsd %xmm15, %xmm10, %xmm10

   vsqrtsd %xmm10, %xmm10, %xmm0
   vzeroupper
   ret
   .size nrm2, .-nrm2

   .section .note.GNU-stack,"",@progbits
