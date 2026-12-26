	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
dot:
	# %rdi = n
	# %rsi = x
	# %rdx = y

	# Use registers:
	# %rax = loop counter (number of elements remaining)
	# %xmm0 = accumulator for sum
	# %xmm1, %xmm2 = temporaries

	movq	%rdi, %rax
	xorpd	%xmm0, %xmm0

	# Handle the case where n is odd: process the first element
	movq	%rax, %rcx
	andq	$1, %rcx
	jz	.Lodd_done

	# Process x[0] * y[0]
	movsd	%xmm1, (%rsi)
	movsd	%xmm2, (%rdx)
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rax

.Lodd_done:
	# Now rax is even. Process in chunks of 2 doubles (16 bytes)
	shr	$1, %rax	# rax = number of 16-byte chunks

	cmpq	$0, %rax
	jle	.Ldone

.Lloop:
	movapd	%xmm1, (%rsi)
	movapd	%xmm2, (%rdx)
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	addq	$16, %rsi
	addq	$16, %rdx
	decq	%rax
	jnz	.Lloop

.Ldone:
	# Horizontal sum: sum the two doubles in xmm0
	movapd	%xmm1, %xmm0
	unpckhpd	%xmm0, %xmm1
	unpcklpd	%xmm0, %xmm0
	addpd	%xmm1, %xmm0

	# Result is in %xmm0
	retq

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
