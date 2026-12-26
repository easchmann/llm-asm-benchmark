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

	# num_vec = (n-2) / 4
	movq	%rsi, %r14
	subq	$2, %r14
	sarq	$2, %r14

	# Load 3.0 broadcast vector
	vmovapd	.LC_3(%rip), %ymm0

	testq	%rbx, %rbx
	jz	.Ldone

.Louter:
	# ===== Pass 1: A -> B =====
	movq	%r14, %rcx
	jz	.Lp1_scl
	movq	%r12, %r15		# r15 = A (source base)
	leaq	8(%r13), %rdx	# rdx = &B[1] (dest base)

.Lp1_vec:
	vmovupd	(%r15), %ymm1		# A[i..i+3]
	vmovupd	8(%r15), %ymm2		# A[i+1..i+4]
	vmovupd	16(%r15), %ymm3		# A[i+2..i+5]
	vaddpd	%ymm2, %ymm1, %ymm1	# ymm1 = ymm1 + ymm2
	vaddpd	%ymm3, %ymm1, %ymm1	# ymm1 = ymm1 + ymm3
	vdivpd	%ymm0, %ymm1, %ymm1	# ymm1 = ymm1 / 3.0
	vmovupd	%ymm1, (%rdx)		# B[i+1..i+4] = ymm1
	addq	$32, %r15
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lp1_vec

.Lp1_scl:
	movq	%r14, %rax
	salq	$2, %rax			# rax = 4 * num_vec
	movq	%rsi, %rcx
	subq	$2, %rcx			# rcx = n - 2
	subq	%rax, %rcx			# rcx = scalar count
	jz	.Lpass2

	movq	%r14, %rax
	salq	$5, %rax			# rax = 32 * num_vec (byte offset)
	leaq	(%r12, %rax), %r15	# r15 = &A[4*num_vec]
	leaq	8(%r13, %rax), %rdx	# rdx = &B[4*num_vec + 1]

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
.Lpass2:
	movq	%r14, %rcx
	jz	.Lp2_scl
	movq	%r13, %r15		# r15 = B (source base)
	leaq	8(%r12), %rdx	# rdx = &A[1] (dest base)

.Lp2_vec:
	vmovupd	(%r15), %ymm1
	vmovupd	8(%r15), %ymm2
	vmovupd	16(%r15), %ymm3
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vdivpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$32, %r15
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lp2_vec

.Lp2_scl:
	movq	%r14, %rax
	salq	$2, %rax
	movq	%rsi, %rcx
	subq	$2, %rcx
	subq	%rax, %rcx
	jz	.Lend_pass2

	movq	%r14, %rax
	salq	$5, %rax
	leaq	(%r13, %rax), %r15	# r15 = &B[4*num_vec]
	leaq	8(%r12, %rax), %rdx	# rdx = &A[4*num_vec + 1]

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
