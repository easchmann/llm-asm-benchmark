	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
dot:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$16, %rsp

	# %rdi = n
	# %rsi = x
	# %rdx = y

	movq	%rdi, %rcx		# save n in rcx as loop counter

	# Initialize sum accumulator
	xorpd	%xmm0, %xmm0	# xmm0 = 0.0

	# Process the first element if n is odd
	movq	%rcx, %rax
	andq	$1, %rax
	jz	.Lodd_done

	# Process x[0] * y[0]
	movsd	%xmm1, (%rsi)
	movsd	%xmm2, (%rdx)
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx

.Lodd_done:
	# Now rcx is even. Process pairs of doubles (16 bytes each)
	movq	%rcx, %rax
	shr	$1, %rax		# rax = number of 16-byte chunks (pairs)

	cmpq	$0, %rax
	jle	.Ldone

.Lloop:
	# Load 2 doubles from x and 2 doubles from y
	movapd	%xmm1, (%rsi)		# xmm1 = x[i], x[i+1]
	movapd	%xmm2, (%rdx)		# xmm2 = y[i], y[i+1]
	mulpd	%xmm2, %xmm1		# xmm1 = x[i]*y[i], x[i+1]*y[i+1]
	addpd	%xmm1, %xmm0		# xmm0 += products
	addq	$16, %rsi
	addq	$16, %rdx
	decq	%rax
	jnz	.Lloop

.Ldone:
	# Sum the two doubles in xmm0: xmm0 = [lo, hi]
	# Use horizontal sum
	movapd	%xmm1, %xmm0
	unpckhpd	%xmm0, %xmm1		# xmm1 = [hi, hi]
	unpcklpd	%xmm0, %xmm0		# xmm0 = [lo, lo]
	addpd	%xmm1, %xmm0		# xmm0 = [lo+hi, lo+hi]

	# Result is in the low double of xmm0 (xmm0)

	addq	$16, %rsp
	popq	%rbp
	retq

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
