	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorl	%r8d, %r8d              # i = 0

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0     # vector partial sums = 0
	leaq	1(%r8), %r10            # r10 = i + 1
	movq	%r10, %r11
	andq	$-4, %r11               # r11 = (i + 1) & -4
	xorl	%r9d, %r9d              # j = 0

.Lvector_test:
	cmpq	%r11, %r9
	jae	.Lreduce
	vmovupd	(%rsi,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvector_test

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar:
	cmpq	%r10, %r9
	jae	.Lstore
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)     # y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi     # advance L by one row
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
