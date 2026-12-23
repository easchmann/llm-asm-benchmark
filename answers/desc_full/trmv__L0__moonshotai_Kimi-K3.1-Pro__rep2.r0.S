	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	movq	%rsi, %r8		# r8 = start of current row of L
	xorl	%r9d, %r9d		# r9 = i

	.p2align 4
.Lrow:
	leaq	1(%r9), %r10		# r10 = number of valid entries, i + 1
	xorl	%eax, %eax		# rax = j

	# Use the scalar loop for short rows.
	cmpq	$16, %r10
	jb	.Lscalar_row

	# Four vector accumulators, processing 16 doubles per iteration.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	.p2align 4
.Lloop16:
	vmovupd	0(%r8,%rax,8), %ymm4
	vmulpd	0(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r8,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%r8,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r8,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
	subq	$16, %r10
	cmpq	$16, %r10
	jae	.Lloop16

	# Process any remaining complete groups of four doubles.
	cmpq	$4, %r10
	jb	.Lreduce

	.p2align 4
.Lloop4:
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %rax
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lloop4

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	# Horizontal sum of the four lanes of ymm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# At most three scalar elements remain.
	testq	%r10, %r10
	jz	.Lstore

.Lvector_tail:
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	decq	%r10
	jnz	.Lvector_tail
	jmp	.Lstore

.Lscalar_row:
	vxorpd	%xmm0, %xmm0, %xmm0

	.p2align 4
.Lscalar_loop:
	vmovsd	(%r8,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	decq	%r10
	jnz	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r9,8)
	incq	%r9
	leaq	(%r8,%rdi,8), %r8	# Advance by n doubles to the next row
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
