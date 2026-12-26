	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Capture the arguments.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8, %rbx		# tmp base
	movq	%r9, %rdi		# current A row
	movq	16(%rbp), %rsi		# B base
	movq	24(%rbp), %rdx		# C base
	movq	32(%rbp), %rcx		# D base/current D row

	vmovapd	%xmm0, %xmm13		# alpha
	vmovapd	%xmm1, %xmm12		# beta

	# Local byte strides: A rows, nj-column rows, and nl-column rows.
	movq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, -48(%rbp)		# sA = 8*nk

	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, -56(%rbp)		# sN = 8*nj

	movq	%r15, %rax
	shlq	$3, %rax
	movq	%rax, -64(%rbp)		# sL = 8*nl

	# Pass 1: tmp = alpha * A * B.
	movq	%r12, %r8		# outer-row countdown
	movq	%rbx, %rax		# current tmp row

.Lp1_row:
	xorl	%r9d, %r9d		# j = 0

.Lp1_vector_test:
	movq	%r13, %r10
	subq	%r9, %r10
	cmpq	$4, %r10
	jl	.Lp1_scalar_test

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%rsi,%r9,8), %r11	# &B[0][j]
	xorl	%r10d, %r10d		# k = 0

.Lp1_vector_k:
	# Form(alpha * A[i][k]) before multiplying by B.
	vmulsd	(%rdi,%r10,8), %xmm13, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	vmulpd	(%r11), %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	-56(%rbp), %r11
	incq	%r10
	cmpq	%r14, %r10
	jl	.Lp1_vector_k

	vmovupd	%ymm0, (%rax,%r9,8)
	addq	$4, %r9
	jmp	.Lp1_vector_test

.Lp1_scalar_test:
	cmpq	%r13, %r9
	jge	.Lp1_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%rsi,%r9,8), %r11	# &B[0][j]
	xorl	%r10d, %r10d		# k = 0

.Lp1_scalar_k:
	vmulsd	(%rdi,%r10,8), %xmm13, %xmm2
	vmulsd	(%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	-56(%rbp), %r11
	incq	%r10
	cmpq	%r14, %r10
	jl	.Lp1_scalar_k

	vmovsd	%xmm0, (%rax,%r9,8)
	incq	%r9
	jmp	.Lp1_scalar_test

.Lp1_row_done:
	addq	-48(%rbp), %rdi		# next A row
	addq	-56(%rbp), %rax		# next tmp row
	decq	%r8
	jnz	.Lp1_row

	# Pass 2: D = beta * D + tmp * C.
	vbroadcastsd	%xmm12, %ymm14
	movq	%r12, %r8		# outer-row countdown
	# RBX is still tmp row zero; RCX is still D row zero.

.Lp2_row:
	xorl	%r9d, %r9d		# j = 0

.Lp2_vector_test:
	movq	%r15, %r10
	subq	%r9, %r10
	cmpq	$4, %r10
	jl	.Lp2_scalar_test

	vmulpd	(%rcx,%r9,8), %ymm14, %ymm0
	leaq	(%rdx,%r9,8), %r11	# &C[0][j]
	xorl	%r10d, %r10d		# k = 0

.Lp2_vector_k:
	vbroadcastsd	(%rbx,%r10,8), %ymm2
	vmulpd	(%r11), %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	-64(%rbp), %r11
	incq	%r10
	cmpq	%r13, %r10
	jl	.Lp2_vector_k

	vmovupd	%ymm0, (%rcx,%r9,8)
	addq	$4, %r9
	jmp	.Lp2_vector_test

.Lp2_scalar_test:
	cmpq	%r15, %r9
	jge	.Lp2_row_done

	vmulsd	(%rcx,%r9,8), %xmm12, %xmm0
	leaq	(%rdx,%r9,8), %r11	# &C[0][j]
	xorl	%r10d, %r10d		# k = 0

.Lp2_scalar_k:
	vmovsd	(%rbx,%r10,8), %xmm2
	vmulsd	(%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	-64(%rbp), %r11
	incq	%r10
	cmpq	%r13, %r10
	jl	.Lp2_scalar_k

	vmovsd	%xmm0, (%rcx,%r9,8)
	incq	%r9
	jmp	.Lp2_scalar_test

.Lp2_row_done:
	addq	-56(%rbp), %rbx		# next tmp row
	addq	-64(%rbp), %rcx		# next D row
	decq	%r8
	jnz	.Lp2_row

	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
