	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function
	.p2align	4
cross_accumulate:
	# Arguments:
	#   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		# b
	movq	%rsi, %rbx		# v
	movq	%rdx, %r12		# n
	movq	%r8,  %r13		# u
	movq	%r9,  %r14		# c

	movq	%r12, %r11
	shlq	$3, %r11		# column stride in bytes
	xorl	%r10d, %r10d		# j = 0

.Lcolumn_loop:
	# Process column j.  Updating u by complete columns implements
	# u += K*b, while the dot product with c computes v[j] += (K^T*c)[j].
	vbroadcastsd	(%r15,%r10,8), %ymm0	# four copies of b[j]
	vpxor	%ymm1, %ymm1, %ymm1		# vector dot-product accumulator
	vxorpd	%xmm5, %xmm5, %xmm5		# scalar tail accumulator

	movq	%r12, %rdx
	andq	$-4, %rdx		# number of elements in vector portion
	xorl	%eax, %eax		# i = 0

.Lvector_loop:
	cmpq	%rdx, %rax
	jae	.Lscalar_tail

	vmovupd	(%rcx,%rax,8), %ymm2		# K[j*n + i .. i+3]
	vmovupd	(%r13,%rax,8), %ymm3		# u[i .. i+3]
	vmulpd	%ymm0, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)

	vmulpd	(%r14,%rax,8), %ymm2, %ymm2	# K values * c values
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	$4, %rax
	jmp	.Lvector_loop

.Lscalar_tail:
	cmpq	%r12, %rax
	jae	.Lfinish_column

	vmovsd	(%rcx,%rax,8), %xmm2
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm2, %xmm4		# K[j*n+i] * b[j]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)

	vmulsd	(%r14,%rax,8), %xmm2, %xmm2	# K[j*n+i] * c[i]
	vaddsd	%xmm2, %xmm5, %xmm5

	incq	%rax
	jmp	.Lscalar_tail

.Lfinish_column:
	# Horizontally sum the four lanes of ymm1, then add the scalar tail.
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1

	vaddsd	(%rbx,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%r10,8)

	addq	%r11, %rcx		# advance to the next matrix column
	incq	%r10
	cmpq	%r12, %r10
	jne	.Lcolumn_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	cross_accumulate, .-cross_accumulate

	.section	.note.GNU-stack,"",@progbits
