	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# R8 = row stride in bytes (8 * n).
	movq	%rdi, %r8
	salq	$3, %r8

	# RAX = row index i.
	xorl	%eax, %eax

.Lrow_loop:
	# R9 = number of valid elements in this row; R10 = byte column offset.
	leaq	1(%rax), %r9
	xorl	%r10d, %r10d
	vxorpd	%ymm0, %ymm0, %ymm0

	cmpq	$4, %r9
	jb	.Lreduce

.Lvector_loop:
	vmovupd	(%rsi,%r10), %ymm1
	vmulpd	(%rdx,%r10), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %r10
	subq	$4, %r9
	cmpq	$4, %r9
	jae	.Lvector_loop

.Lreduce:
	# Reduce the four vector lanes to the low double of XMM0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%r9, %r9
	jz	.Lstore

.Lscalar_loop:
	vmovsd	(%rsi,%r10), %xmm1
	vmulsd	(%rdx,%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r10
	decq	%r9
	jnz	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx)

	# Advance to the next matrix row and output element.
	addq	%r8, %rsi
	addq	$8, %rcx
	incq	%rax
	cmpq	%rdi, %rax
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
