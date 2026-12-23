	.text
	.globl	syrk
	.type	syrk, @function
	.p2align	4
syrk:
	# System V arguments:
	#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
	#   rdx = C, rcx = A

	pushq	%rbp
	pushq	%rbx
	pushq	%r14
	pushq	%r15

	leaq	(,%rsi,8), %r11		# A row stride in bytes
	xorl	%r8d, %r8d		# i = 0

.Lrow_loop:
	cmpq	%rdi, %r8
	jge	.Ldone

	# r14 = &A[i,0]
	movq	%r8, %rax
	imulq	%rsi, %rax
	leaq	(%rcx,%rax,8), %r14

	# r15 = &C[i,0]
	movq	%r8, %rax
	imulq	%rdi, %rax
	leaq	(%rdx,%rax,8), %r15

	movq	%r15, %rbp		# rbp = &C[i,j]
	movq	%rcx, %rbx		# rbx = &A[j,0], initially j = 0
	xorl	%r9d, %r9d		# j = 0

.Lcolumn_loop:
	cmpq	%r8, %r9
	jg	.Lnext_row		# process only j <= i

	# Compute the dot product of A rows i and j.
	vxorpd	%ymm2, %ymm2, %ymm2	# four-lane accumulator
	xorl	%r10d, %r10d		# k = 0

	movq	%rsi, %rax
	andq	$-4, %rax		# number of elements in AVX loop

.Lvector_loop:
	cmpq	%rax, %r10
	jge	.Lvector_done

	vmovupd	(%r14,%r10,8), %ymm3
	vmovupd	(%rbx,%r10,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %r10
	jmp	.Lvector_loop

.Lvector_done:
	# Horizontal sum of ymm2 into the low double of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rsi, %r10
	jge	.Ldot_done

	vmovsd	(%r14,%r10,8), %xmm3
	vmulsd	(%rbx,%r10,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%r10
	jmp	.Lscalar_loop

.Ldot_done:
	# C[i,j] = alpha * dot + beta * C[i,j]
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%rbp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbp)

	addq	$8, %rbp		# next C column
	addq	%r11, %rbx		# next A row (j + 1)
	incq	%r9
	jmp	.Lcolumn_loop

.Lnext_row:
	incq	%r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
