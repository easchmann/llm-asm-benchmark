.globl scal
	.text
scal:
	# rdi = n, xmm0 = a, rsi = x
	testq	%rdi, %rdi
	jle	.Ldone          # if n <= 0, return

	# Broadcast a to both lanes of xmm0: xmm0 = [a, a]
	unpcklpd	%xmm0, %xmm0

	# Save remainder and number of 4-element blocks
	movq	%rdi, %rcx
	movq	%rcx, %rax
	andq	$3, %rax        # remainder = n % 4
	shrq	$2, %rcx        # blocks = n / 4

	testq	%rcx, %rcx
	jz	.Lhandle_rem

	# Process 4 doubles at a time using two XMM registers
.Lquad_loop:
	movupd	(%rsi), %xmm1
	movupd	16(%rsi), %xmm2
	mulpd	%xmm0, %xmm1
	mulpd	%xmm0, %xmm2
	movupd	%xmm1, (%rsi)
	movupd	%xmm2, 16(%rsi)
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lquad_loop

.Lhandle_rem:
	testq	%rax, %rax
	jz	.Ldone

	# If remainder >= 2, process one pair
	cmpq	$2, %rax
	jl	.Lsingle
	movupd	(%rsi), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	%xmm1, (%rsi)
	addq	$16, %rsi
	subq	$2, %rax
	jz	.Ldone

	# Process the final single element
.Lsingle:
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)

.Ldone:
	ret
