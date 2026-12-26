	.section	.rodata
	.p2align	3
.LC0:
	.double		0.2

	.text
	.p2align	4
	.globl		jacobi2d
	.type		jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B
	movq	%rdi, %r15		# time steps remaining

	leaq	-2(%rsi), %r14		# interior rows/columns: n - 2
	movq	%rsi, %rbx
	shlq	$3, %rbx		# row stride in bytes
	movq	%rbx, %rbp
	negq	%rbp			# negative row stride

	vbroadcastsd	.LC0(%rip), %ymm7

.Ltime_loop:
	#
	# First half-step: B interior = 0.2 * five-point sum of A.
	#
	leaq	8(%r12,%rbx), %r8	# &A[1][1]
	leaq	8(%r13,%rbx), %r9	# &B[1][1]
	movq	%r14, %r10		# interior rows remaining

.LB_row:
	movq	%r14, %r11		# interior columns remaining

.LB_vector_test:
	cmpq	$4, %r11
	jb	.LB_scalar_test

	vmovupd	(%r8), %ymm0		# center
	vaddpd	-8(%r8), %ymm0, %ymm0	# left
	vaddpd	8(%r8), %ymm0, %ymm0	# right
	vaddpd	(%r8,%rbp), %ymm0, %ymm0	# up
	vaddpd	(%r8,%rbx), %ymm0, %ymm0	# down
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r11
	jmp	.LB_vector_test

.LB_scalar_test:
	testq	%r11, %r11
	jz	.LB_row_done

.LB_scalar:
	vmovsd	(%r8), %xmm0
	vaddsd	-8(%r8), %xmm0, %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vaddsd	(%r8,%rbp), %xmm0, %xmm0
	vaddsd	(%r8,%rbx), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.LB_scalar

.LB_row_done:
	# Skip the right border of this row and the left border of the next.
	addq	$16, %r8
	addq	$16, %r9
	decq	%r10
	jnz	.LB_row

	#
	# Second half-step: A interior = 0.2 * five-point sum of B.
	#
	leaq	8(%r13,%rbx), %r8	# &B[1][1]
	leaq	8(%r12,%rbx), %r9	# &A[1][1]
	movq	%r14, %r10		# interior rows remaining

.LA_row:
	movq	%r14, %r11		# interior columns remaining

.LA_vector_test:
	cmpq	$4, %r11
	jb	.LA_scalar_test

	vmovupd	(%r8), %ymm0
	vaddpd	-8(%r8), %ymm0, %ymm0
	vaddpd	8(%r8), %ymm0, %ymm0
	vaddpd	(%r8,%rbp), %ymm0, %ymm0
	vaddpd	(%r8,%rbx), %ymm0, %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %r11
	jmp	.LA_vector_test

.LA_scalar_test:
	testq	%r11, %r11
	jz	.LA_row_done

.LA_scalar:
	vmovsd	(%r8), %xmm0
	vaddsd	-8(%r8), %xmm0, %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vaddsd	(%r8,%rbp), %xmm0, %xmm0
	vaddsd	(%r8,%rbx), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%r11
	jnz	.LA_scalar

.LA_row_done:
	addq	$16, %r8
	addq	$16, %r9
	decq	%r10
	jnz	.LA_row

	decq	%r15
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
