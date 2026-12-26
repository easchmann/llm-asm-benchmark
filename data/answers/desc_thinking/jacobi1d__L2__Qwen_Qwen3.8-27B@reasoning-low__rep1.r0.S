	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 32
.LC_one_third:
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555
	.quad	0x3FD5555555555555

	.text
jacobi1d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = tsteps
	movq	%rsi, %r13		# r13 = n
				# rdx = A, rcx = B

	leaq	-2(%r13), %r12	# r12 = n - 2 (interior element count)

	# r15 = (n-2) % 4
	# rbx = (n-2) / 4  (number of 4-wide vector iterations)
	movq	%r12, %rax
	andq	$3, %rax
	movq	%rax, %r15
	movq	%r12, %rax
	shrq	$2, %rax
	movq	%rax, %rbx

.L_outer:
	# ---------- A -> B ----------
	movq	%rdx, %r8		# r8 = &A[0]
	leaq	8(%rcx), %r9	# r9 = &B[1]
	movq	%rbx, %rax		# rax = vec_count

	testq	%rax, %rax
	jz	.L_vec_AB_end
.L_vec_AB:
	vmovupd	0(%r8), %ymm0
	vmovupd	8(%r8), %ymm1
	vmovupd	16(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.LC_one_third(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r9)
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jnz	.L_vec_AB
.L_vec_AB_end:

	# Scalar tail for A -> B
	movq	%r15, %rax
	testq	%rax, %rax
	jz	.L_scalar_AB_end
.L_scalar_AB:
	movsd	0(%r8), %xmm0
	addsd	8(%r8), %xmm0
	addsd	16(%r8), %xmm0
	mulsd	.LC_one_third(%rip), %xmm0
	movsd	%xmm0, 0(%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jnz	.L_scalar_AB
.L_scalar_AB_end:

	# ---------- B -> A ----------
	movq	%rcx, %r8		# r8 = &B[0]
	leaq	8(%rdx), %r9	# r9 = &A[1]
	movq	%rbx, %rax		# rax = vec_count

	testq	%rax, %rax
	jz	.L_vec_BA_end
.L_vec_BA:
	vmovupd	0(%r8), %ymm0
	vmovupd	8(%r8), %ymm1
	vmovupd	16(%r8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.LC_one_third(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r9)
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jnz	.L_vec_BA
.L_vec_BA_end:

	# Scalar tail for B -> A
	movq	%r15, %rax
	testq	%rax, %rax
	jz	.L_scalar_BA_end
.L_scalar_BA:
	movsd	0(%r8), %xmm0
	addsd	8(%r8), %xmm0
	addsd	16(%r8), %xmm0
	mulsd	.LC_one_third(%rip), %xmm0
	movsd	%xmm0, 0(%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jnz	.L_scalar_BA
.L_scalar_BA_end:

	decq	%r14
	jnz	.L_outer

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d
