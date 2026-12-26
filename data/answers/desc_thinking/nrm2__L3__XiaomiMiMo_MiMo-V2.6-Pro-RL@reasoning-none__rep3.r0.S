   .text
   .globl nrm2
   .type nrm2, @function
nrm2:
   xorl %r9d, %r9d
   vpxor %ymm0, %ymm0, %ymm0
   vxorpd %ymm10, %ymm10, %ymm10   /* accumulator A */
   vxorpd %ymm11, %ymm11, %ymm11   /* accumulator B */
   vxorpd %ymm12, %ymm12, %ymm12   /* accumulator C */
   vxorpd %ymm13, %ymm13, %ymm13   /* accumulator D */

   movq %rdi, %rcx
   shrq $4, %rcx
   jz .Ltail

   /* main loop: 16 doubles per iteration */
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

   /* combine the four AVX accumulators */
   vaddpd %ymm11, %ymm10, %ymm10
   vaddpd %ymm13, %ymm12, %ymm12
   vaddpd %ymm12, %ymm10, %ymm10

   /* tail: handle the remaining full ymm blocks */
.Ltail:
   movq %rdi, %rcx
   andq $15, %rcx
   movq %rcx, %r8
   andq $%7, %r8          /* r8 = rcx % 8 */
   shrq $3, %rcx          /* rcx = rcx / 8 */

   testq %rcx, %rcx
   jz .Ltail2

   vmovupd (%rsi,%r9,8), %ymm1
   vmulpd %ymm1, %ymm1, %ymm1
   vaddpd %ymm1, %ymm10, %ymm10
   addq $8, %r9
   subq $1, %rcx
   jnz .Ltail

.Ltail2:
   testq %r8, %r8
   jz .Ldone

   /* handle 4 doubles */
   cmpq $4, %r8
   jb .Ltail1
   vmovsd (%rsi,%r9,8), %xmm1
   vmovsd 8(%rsi,%r9,8), %xmm2
   vmovsd 16(%rsi,%r9,8), %xmm3
   vmovsd 24(%rsi,%r9,8), %xmm4
   vmulsd %xmm1, %xmm1, %xmm1
   vmulsd %xmm2, %xmm2, %xmm2
   vmulsd %xmm3, %xmm3, %xmm3
   vmulsd %xmm4, %xmm4, %xmm4
   vaddsd %xmm1, %xmm10, %xmm10
   vaddsd %xmm2, %xmm10, %xmm10
   vaddsd %xmm3, %xmm10, %xmm10
   vaddsd %xmm4, %xmm10, %xmm10
   addq $4, %r9
   subq $4, %r8

.Ltail1:
   testq %r8, %r8
   jz .Ldone

.Ltail1loop:
   vmovsd (%rsi,%r9,8), %xmm1
   vmulsd %xmm1, %xmm1, %xmm1
   vaddsd %xmm1, %xmm10, %xmm10
   addq $1, %r9
   subq $1, %r8
   jnz .Ltail1loop

.Ldone:
   /* horizontal sum of the 4 doubles in ymm10 */
   vextracti128 $1, %ymm10, %xmm1
   vaddpd %xmm1, %xmm10, %xmm10
   vunpckhpd %xmm10, %xmm10, %xmm1
   vaddsd %xmm1, %xmm10, %xmm10

   vsqrtsd %xmm10, %xmm10, %xmm0
   vzeroupper
   ret
   .size nrm2, .-nrm2

   .section .note.GNU-stack,"",@progbits
