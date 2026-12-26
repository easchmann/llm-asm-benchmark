	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	movq	%rsi, %r8		# current row base
	xorl	%r9d, %r9d		# i = 0
	movq	%rdi, %rax
	shlq	$3, %rax		# row stride = 8*n bytes

.Lrow:
	leaq	1(%r9), %r11
	andq	$-4, %r11		# vector endpoint: (i+1) & ~3
	xorl	%r10d, %r10d		# j = 0
	vxorpd	%ymm0, %ymm0, %ymm0

	cmpq	%r11, %r10
	jae	.Lreduce

.Lvector:
	vmovupd	(%r8,%r10,8), %ymm1
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lvector

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltail_test:
	cmpq	%r9, %r10
	ja	.Lstore
	vmovsd	(%r8,%r10,8), %xmm1
	vmulsd	(%rdx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ltail_test

.Lstore:
	vmovsd	%xmm0, (%rcx,%r9,8)
	addq	%rax, %r8
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv
