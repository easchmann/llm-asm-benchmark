/* prefix_sum: computes cumulative sum of array a and stores in out.
   void prefix_sum(long n, const long *a, long *out)
   Uses SSE2 to process two elements at a time. */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xor	%eax, %eax			# sum = 0

	# Save a copy of n (for odd/even check later)
	mov	%rdi, %r10

	# Process pairs (two elements per iteration) while n >= 2
	mov	%rdi, %rcx
	shr	$1, %rcx			# pairs = n / 2
	jz	.Lremainder			# no pairs, go to remainder

	.align 16
.Lpair_loop:
	# Load two longs: [a[i], a[i+1]]
	movdqu	(%rsi), %xmm0

	# Compute pairwise prefix inside the pair:
	#   %xmm1 = [0, a[i]]       (shift right by 8 bytes)
	movdqa	%xmm0, %xmm1
	psrldq	$8, %xmm1
	#   %xmm1 = [a[i], a[i]+a[i+1]]
	paddq	%xmm0, %xmm1

	# Add the running sum to both elements
	movq	%rax, %xmm2
	punpcklqdq %xmm2, %xmm2		# broadcast sum to upper half
	paddq	%xmm2, %xmm1		# [sum+a[i], sum+a[i]+a[i+1]]

	# Store result
	movdqu	%xmm1, (%rdx)

	# Update sum with the high element (which equals the new running sum)
	movdqa	%xmm1, %xmm2
	psrldq	$8, %xmm2
	movq	%xmm2, %rax

	# Advance pointers by 2 longs
	add	$16, %rsi
	add	$16, %rdx

	dec	%rcx
	jne	.Lpair_loop

.Lremainder:
	# If n is odd, handle the last element
	test	$1, %r10b
	jz	.Ldone

	movq	(%rsi), %rcx
	addq	%rcx, %rax
	movq	%rax, (%rdx)

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
