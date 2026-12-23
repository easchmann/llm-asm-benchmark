	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# R8 = matrix row stride in bytes (8 * n).
	movq	%rdi, %r8
	shlq	$3, %r8

	# R9 = row index i.  RSI and RCX advance through L rows and y.
	xorl	%r9d, %r9d

.Lrow:
	# R10 = m = i + 1; R11 = V = m rounded down to a multiple of 4.
	leaq	1(%r9), %r10
	movq	%r10, %r11
	andq	$-4, %r11

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# RAX = j

.Lvector_test:
	cmpq	%r11, %rax
	jae	.Lreduce

	vmovupd	(%rsi,%rax,8), %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lvector_test

.Lreduce:
	# Reduce four double-precision lanes to XMM0[63:0].
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltail_test:
	cmpq	%r10, %rax
	jae	.Lstore

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Ltail_test

.Lstore:
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rcx
	addq	%r8, %rsi
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
