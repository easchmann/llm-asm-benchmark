/* prefix_sum: computes cumulative sum of array a and stores in out.
   void prefix_sum(long n, const long *a, long *out)
   Uses SSE2 to process two elements at a time. */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	xor	%eax, %eax			# sum = 0
	mov	%rdi, %r10			# save n for odd check

	mov	%rdi, %rcx
	shr	$1, %rcx			# pairs = n / 2
	jz	.Lremainder

.Lpair_loop:
	movdqu	(%rsi), %xmm0			# load [a[i], a[i+1]]

	# Create [0, a[i]] by left shifting the low 64 bits into high
	movdqa	%xmm0, %xmm1
	pslldq	$8, %xmm1			# [0, a[i]]  (correct)

	# [a[i], a[i] + a[i+1]]
	paddq	%xmm0, %xmm1

	# Add running sum to both
	movq	%rax, %xmm2
	punpcklqdq %xmm2, %xmm2		# broadcast sum
	paddq	%xmm2, %xmm1		# [sum+a[i], sum+a[i]+a[i+1]]

	movdqu	%xmm1, (%rdx)		# store two results

	# Update sum = second element of xmm1
	movdqa	%xmm1, %xmm2
	psrldq	$8, %xmm2
	movq	%xmm2, %rax

	add	$16, %rsi
	add	$16, %rdx

	dec	%rcx
	jne	.Lpair_loop

.Lremainder:
	test	$1, %r10b
	jz	.Ldone

	movq	(%rsi), %rcx
	addq	%rcx, %rax
	movq	%rax, (%rdx)

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
