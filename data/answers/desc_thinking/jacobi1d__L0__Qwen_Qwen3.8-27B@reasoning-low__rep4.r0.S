	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 32
.LC_3:
	.double	3.0, 3.0, 3.0, 3.0

	.text
jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = tsteps
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Compute num_vec = (n-2) / 4
	movq	%rsi, %r14
	subq	$2, %r14
	sarq	$2, %r14		# r14 = num_vec

	# Load 3.0 vector constant
	vmovapd	.LC_3(%rip), %ymm0

	testq	%rbx, %rbx
	jz	.Ldone

.Louter:
	# ===== Pass 1: A -> B =====
	# src = r12 (A), dst = r13 (B)

	# Vector loop
	movq	%r14, %rcx		# rcx = num_vec
	jz	.Lp1_scl
	leaq	(%r12), %r15		# r15 = &A[0] (left load base)
	leaq	8(%r13), %rdx		# rdx = &B[1] (dst base)

.Lp1_vec:
	vmovupd	%ymm1, (%r15)
	vmovupd	%ymm2, 8(%r15)
	vmovupd	%ymm3, 16(%r15)
	vaddpd	%ymm1, %ymm1, %ymm2
	vaddpd	%ymm1, %ymm1, %ymm3
	vdivpd	%ymm1, %ymm1, %ymm0
	vmovupd	%ymm1, (%rdx)
	addq	$32, %r15
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lp1_vec
	vzeroupper

	# Scalar tail for pass 1
.Lp1_scl:
	# num_scalar = (n-2) - 4*num_vec
	movq	%r14, %rax
	salq	$2, %rax		# rax = 4 * num_vec
	movq	%rsi, %rcx
	subq	$2, %rcx		# rcx = n-2
	subq	%rax, %rcx		# rcx = num_scalar
	jz	.Lpass2

	# Set up pointers
	# r15 = &A[4*num_vec], rdx = &B[4*num_vec+1]
	movq	%r14, %rax
	salq	$5, %rax		# rax = 32 * num_vec
	leaq	(%r12, %rax, 1), %r15
	leaq	8(%r13, %rax, 1), %rdx

.Lp1_scl_loop:
	movsd	(%r15), %xmm1
	addsd	8(%r15), %xmm1
	addsd	16(%r15), %xmm1
	divsd	.LC_3(%rip), %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %r15
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lp1_scl_loop

	# ===== Pass 2: B -> A =====
	# src = r13 (B), dst = r12 (A)
.Lpass2:
	# Vector loop
	movq	%r14, %rcx
	jz	.Lp2_scl
	leaq	(%r13), %r15		# r15 = &B[0]
	leaq	8(%r12), %rdx		# rdx = &A[1]

.Lp2_vec:
	vmovupd	%ymm1, (%r15)
	vmovupd	%ymm2, 8(%r15)
	vmovupd	%ymm3, 16(%r15)
	vaddpd	%ymm1, %ymm1, %ymm2
	vaddpd	%ymm1, %ymm1, %ymm3
	vdivpd	%ymm1, %ymm1, %ymm0
	vmovupd	%ymm1, (%rdx)
	addq	$32, %r15
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lp2_vec
	vzeroupper

	# Scalar tail for pass 2
.Lp2_scl:
	movq	%r14, %rax
	salq	$2, %rax
	movq	%rsi, %rcx
	subq	$2, %rcx
	subq	%rax, %rcx
	jz	.Lend_pass2

	# r15 = &B[4*num_vec], rdx = &A[4*num_vec+1]
	movq	%r14, %rax
	salq	$5, %rax
	leaq	(%r13, %rax, 1), %r15
	leaq	8(%r12, %rax, 1), %rdx

.Lp2_scl_loop:
	movsd	(%r15), %xmm1
	addsd	8(%r15), %xmm1
	addsd	16(%r15), %xmm1
	divsd	.LC_3(%rip), %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %r15
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lp2_scl_loop

.Lend_pass2:
	decq	%rbx
	jnz	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi1d, .-jacobi1d
