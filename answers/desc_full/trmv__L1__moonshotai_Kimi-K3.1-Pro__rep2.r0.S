	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	leaq	0(,%rdi,8), %r8		# row stride in bytes
	movq	%rsi, %r9		# pointer to current row
	xorl	%r10d, %r10d		# i = 0

	.p2align	4
.Lrow_loop:
	leaq	1(%r10), %r11		# number of terms in row i: i + 1
	vxorpd	%ymm0, %ymm0, %ymm0	# four partial sums

	movq	%r11, %rsi
	andq	$-4, %rsi		# length of the four-wide vectorized part
	xorl	%eax, %eax		# j = 0

	.p2align	4
.Lvector_test:
	cmpq	%rsi, %rax
	jae	.Lreduce

	vmovupd	(%r9,%rax,8), %ymm1
	vmulpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	# Reduce the four partial sums to the low element of xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Accumulate the remaining zero to three terms.
	cmpq	%r11, %rax
	jae	.Lstore

	.p2align	4
.Lscalar_loop:
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%r11, %rax
	jb	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r10,8)
	addq	%r8, %r9		# advance to the next matrix row
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
