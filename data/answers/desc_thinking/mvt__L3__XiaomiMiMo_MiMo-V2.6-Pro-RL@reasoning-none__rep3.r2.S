	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi			# save n

	# ============ Part 1: x1 += A * y_1 ============
	xorq	%r12, %r12		# i = 0

.Lrow:
	cmpq	(%rsp), %r12
	jge	.Lcol_start

	movq	%r12, %rbx
	imulq	(%rsp), %rbx		# rbx = i*n
	leaq	(%r9, %rbx, 8), %r15	# r15 = &A[i*n]

	movq	(%rsp), %rax
	andq	$-4, %rax		# rax = (n/4)*4

	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r13, %r13		# j = 0

	cmpq	$4, %rax
	jl	.Lrow_scalar

.Lrow_vec:
	vmovupd	(%r15, %r13, 8), %ymm2
	vmovupd	(%rcx, %r13, 8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r13
	cmpq	%rax, %r13
	jl	.Lrow_vec

	# horizontal sum ymm0 -> xmm0[0]
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

.Lrow_scalar:
	cmpq	(%rsp), %r13
	jge	.Lrow_store

.Lrow_sloop:
	movsd	(%r15, %r13, 8), %xmm2
	mulsd	(%rcx, %r13, 8), %xmm2
	addsd	%xmm2, %xmm0
	incq	%r13
	cmpq	(%rsp), %r13
	jl	.Lrow_sloop

.Lrow_store:
	leaq	(%rsi, %r12, 8), %r14
	vaddsd	(%r14), %xmm0, %xmm2
	vmovsd	%xmm2, (%r14)
	incq	%r12
	jmp	.Lrow

	# ============ Part 2: x2 += A^T * y_2 ============
.Lcol_start:
	xorq	%r12, %r12

.Lcol:
	cmpq	(%rsp), %r12
	jge	.Ldone

	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r13, %r13

.Lcol_inner:
	movq	%r13, %rbx
	imulq	(%rsp), %rbx
	addq	%r12, %rbx		# rbx = i*n + j
	movsd	(%r9, %rbx, 8), %xmm2
	mulsd	(%r8, %r13, 8), %xmm2
	addsd	%xmm2, %xmm0
	incq	%r13
	cmpq	(%rsp), %r13
	jl	.Lcol_inner

	leaq	(%rdx, %r12, 8), %r14
	vaddsd	(%r14), %xmm0, %xmm2
	vmovsd	%xmm2, (%r14)
	incq	%r12
	jmp	.Lcol

.Ldone:
	vzeroupper
	popq	%rdi
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mvt, .-mvt
