	.text
	.globl scal
	.type scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	movsd	%xmm0, %xmm1		# save a for scalar tail
	unpcklpd %xmm0, %xmm0		# xmm0 = [a, a]

	movq	%rsi, %rdx		# rdx = x (current pointer)
	leaq	(%rsi,%rdi,8), %rcx	# rcx = x + n (end pointer)

	# Try to use 4x unrolled SSE2 loop if we have at least 4 elements
	movq	%rcx, %rax
	subq	%rdx, %rax		# rax = total bytes
	cmpq	$32, %rax
	jb	.L_try2

.L_loop4:
	movupd	(%rdx), %xmm2
	movupd	16(%rdx), %xmm3
	mulpd	%xmm0, %xmm2
	mulpd	%xmm0, %xmm3
	movupd	%xmm2, (%rdx)
	movupd	%xmm3, 16(%rdx)
	addq	$32, %rdx
	# check if we have at least 4 more doubles (32 bytes)
	movq	%rcx, %rax
	subq	%rdx, %rax
	cmpq	$32, %rax
	jae	.L_loop4

.L_try2:
	movq	%rcx, %rax
	subq	%rdx, %rax
	cmpq	$16, %rax
	jb	.L_scalar

	movupd	(%rdx), %xmm2
	mulpd	%xmm0, %xmm2
	movupd	%xmm2, (%rdx)
	addq	$16, %rdx

.L_scalar:
	cmpq	%rdx, %rcx
	jbe	.L_done
	movsd	(%rdx), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)
	addq	$8, %rdx
	jmp	.L_scalar

.L_done:
	ret
	.size scal, .-scal
	.section	.note.GNU-stack,"",@progbits
