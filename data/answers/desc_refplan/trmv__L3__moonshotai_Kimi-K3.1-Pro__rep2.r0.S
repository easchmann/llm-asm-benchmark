	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorl	%r8d, %r8d              # i = 0

.Lrow:
	leaq	1(%r8), %r10            # r10 = i + 1 = used row length
	movq	%r10, %r11
	andq	$-4, %r11               # r11 = vectorized length
	vxorpd	%ymm0, %ymm0, %ymm0     # four partial sums
	xorl	%r9d, %r9d              # j = 0

.Lvector_loop:
	cmpq	%r11, %r9
	jge	.Lreduce
	vmovupd	(%rsi,%r9,8), %ymm1
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%r10, %r9
	jge	.Lstore
	vmovsd	(%rdx,%r9,8), %xmm1
	vmulsd	(%rsi,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)
	leaq	(%rsi,%rdi,8), %rsi     # advance L by one row: 8*n bytes
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
