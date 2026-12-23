	.text
	.p2align	4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %rax
	shlq	$3, %rax			/* row stride in bytes */
	xorl	%r10d, %r10d			/* i = 0 */
.Lgesummv_row:
	xorpd	%xmm2, %xmm2			/* tmp accumulator */
	xorpd	%xmm3, %xmm3			/* y accumulator */
	xorl	%r11d, %r11d			/* j = 0 */
.Lgesummv_col:
	movsd	(%r8,%r11,8), %xmm4		/* x[j] */
	movsd	(%rsi,%r11,8), %xmm5		/* A[i*n + j] */
	mulsd	%xmm4, %xmm5
	addsd	%xmm2, %xmm5			/* A*x + tmp */
	movapd	%xmm5, %xmm2

	movsd	(%rdx,%r11,8), %xmm6		/* B[i*n + j] */
	mulsd	%xmm4, %xmm6
	addsd	%xmm3, %xmm6			/* B*x + y */
	movapd	%xmm6, %xmm3

	incq	%r11
	cmpq	%rdi, %r11
	jne	.Lgesummv_col

	movsd	%xmm2, (%rcx)			/* tmp[i] */

	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4			/* alpha * tmp[i] */
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5			/* beta * y[i] */
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%r9)			/* y[i] */

	addq	%rax, %rsi
	addq	%rax, %rdx
	addq	$8, %rcx
	addq	$8, %r9
	incq	%r10
	cmpq	%rdi, %r10
	jne	.Lgesummv_row
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
