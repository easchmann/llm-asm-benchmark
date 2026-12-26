	.text
	.globl trmv
	.type trmv, @function
trmv:
	leaq	(,%rdi,8), %rax		# rax = row stride in bytes
	xorl	%r8d, %r8d		# i = 0

.Ltrmv_row:
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial sums = 0
	leaq	1(%r8), %r10		# r10 = i + 1
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = (i + 1) rounded down to 4
	xorl	%r9d, %r9d		# j = 0
	testq	%r11, %r11
	je	.Ltrmv_reduce

.Ltrmv_vector:
	vmovupd	(%rsi,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jl	.Ltrmv_vector

.Ltrmv_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%r10, %r9
	jge	.Ltrmv_store

.Ltrmv_scalar:
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r10, %r9
	jl	.Ltrmv_scalar

.Ltrmv_store:
	vmovsd	%xmm0, (%rcx,%r8,8)
	incq	%r8
	addq	%rax, %rsi
	cmpq	%rdi, %r8
	jl	.Ltrmv_row

	vzeroupper
	ret
	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
