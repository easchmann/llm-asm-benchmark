/* 
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Inclusive prefix sum of 64-bit signed longs (wrapping/two's complement adds,
 * which is what the C reference does in practice).
 *
 * System V AMD64:   rdi = n,  rsi = a,  rdx = out
 *
 * Algorithm
 * ---------
 * Main loop: 4 elements per AVX2 iteration (256-bit vectors).
 *
 *   e  = [e0, e1, e2, e3]
 *   (1) e + (e shifted left 8 bytes, per 128-bit lane) = [e0, s1, e2, s3]
 *                                                    s1 = e0+e1, s3 = e2+e3
 *   (2) broadcast lane 1 of (1), then clear low 128 bits  = [0, 0, s1, s1]
 *   (3) (1) + (2)   = [e0, e0+e1, e0+e1+e2, e0+...+e3]   (in-block scan)
 *   (4) (3) + running-total broadcast = output of this block
 *   (5) new running total = last lane of (4), broadcast with vpermq
 *
 * The remaining n & 3 elements are finished with scalar code.
 *
 * No calls, no callee-saved registers used, no stack usage.
 */

	.text
	.p2align 4,,15
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	cmpq	$4, %rdi
	jb	.L_scalar_zero		/* n < 4: pure scalar path */

	vpxor	%ymm3, %ymm3, %ymm3	/* zero                          */
	vpxor	%ymm5, %ymm5, %ymm5	/* running total, in every lane  */

	movq	%rdi, %rcx
	shrq	$2, %rcx		/* rcx = n / 4 (>= 1)            */

	.p2align 4
.L_v4:
	vmovdqu	(%rsi), %ymm0		/* ymm0 = [e0,e1,e2,e3]                 */
	vpslldq	$8, %ymm0, %ymm1	/* ymm1 = [0,e0,0,e2]                   */
	vpaddq	%ymm1, %ymm0, %ymm0	/*      = [e0, s1, e2, s3]              */
	vpermq	$0x55, %ymm0, %ymm2	/* ymm2 = [s1,s1,s1,s1]                 */
	vpblendd $0x0F, %ymm3, %ymm2, %ymm2
					/* ymm2 = [0,0,s1,s1]  (low half = zero)*/
	vpaddq	%ymm2, %ymm0, %ymm0	/* in-block inclusive scan              */
	vpaddq	%ymm5, %ymm0, %ymm0	/* add running total                    */
	vmovdqu	%ymm0, (%rdx)		/* out[i..i+3]                          */
	vpermq	$0xFF, %ymm0, %ymm5	/* new total = last lane, splatted      */
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.L_v4

	vmovq	%xmm5, %rax		/* scalar running total = carry         */
	jmp	.L_scalar_tail

.L_scalar_zero:
	xorq	%rax, %rax		/* running total = 0                    */

.L_scalar_tail:
	movq	%rdi, %rcx
	andq	$3, %rcx		/* remaining = n & 3                    */
	jz	.L_done
.L_scalar:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.L_scalar

.L_done:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
