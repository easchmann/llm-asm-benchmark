	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Save the scalar arguments in the local stack frame.
	vmovsd	%xmm0, -48(%rbp)		# alpha
	vmovsd	%xmm1, -56(%rbp)		# beta

	movq	%rdi, %r12			# n
	movq	%rsi, %r13			# A
	movq	%rdx, %r14			# u1
	movq	%rcx, %r15			# v1
	movq	%r8,  %rbx			# u2
						# r9 = v2

	#
	# A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	#
	movq	%r13, %rdi			# current A row
	movq	%r14, %rsi			# current u1 element
	movq	%rbx, %rdx			# current u2 element
	movq	%r12, %r8			# rows remaining

	.p2align 4
.La_row:
	vbroadcastsd	(%rsi), %ymm4		# u1[i]
	vbroadcastsd	(%rdx), %ymm5		# u2[i]

	movq	%rdi, %r10			# A cursor
	movq	%r15, %r11			# v1 cursor
	movq	%r9,  %rcx			# v2 cursor
	movq	%r12, %rax			# columns remaining

	cmpq	$4, %rax
	jb	.La_tail_check

	.p2align 4
.La_vector:
	vmovupd	(%r10), %ymm0
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)

	addq	$32, %r10
	addq	$32, %r11
	addq	$32, %rcx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.La_vector

.La_tail_check:
	testq	%rax, %rax
	jz	.La_row_done

.La_tail:
	vmovsd	(%r10), %xmm0
	vmovsd	(%r11), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vmulsd	%xmm5, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)

	addq	$8, %r10
	addq	$8, %r11
	addq	$8, %rcx
	decq	%rax
	jnz	.La_tail

.La_row_done:
	movq	%r10, %rdi			# next row of A
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8
	jnz	.La_row

	#
	# x[j] += beta * sum_i(A[i,j] * y[i]) + z[j]
	#
	# Four output columns are accumulated together.  Each vector lane
	# corresponds to one output column, so all A loads remain contiguous.
	#
	movq	32(%rbp), %r14			# y
	movq	24(%rbp), %r15			# x
	movq	40(%rbp), %rbx			# z

	movq	%r12, %r11
	shlq	$3, %r11			# A row stride in bytes

	movq	%r13, %r10			# A + current column
	movq	%r15, %rsi			# x cursor
	movq	%rbx, %rdx			# z cursor
	movq	%r12, %rax			# columns remaining
	vbroadcastsd	-56(%rbp), %ymm7	# beta

	cmpq	$4, %rax
	jb	.Lx_tail_check

	.p2align 4
.Lx_vector:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rdi			# strided A cursor
	movq	%r14, %r9			# y cursor
	movq	%r12, %r8			# rows remaining

	.p2align 4
.Lx_vector_rows:
	vmovupd	(%rdi), %ymm1
	vbroadcastsd	(%r9), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	%r11, %rdi
	addq	$8, %r9
	decq	%r8
	jnz	.Lx_vector_rows

	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	(%rsi), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)

	addq	$32, %r10
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lx_vector

.Lx_tail_check:
	testq	%rax, %rax
	jz	.Lw_setup

.Lx_scalar:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rdi
	movq	%r14, %r9
	movq	%r12, %r8

.Lx_scalar_rows:
	vmovsd	(%rdi), %xmm1
	vmulsd	(%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%r11, %rdi
	addq	$8, %r9
	decq	%r8
	jnz	.Lx_scalar_rows

	vmulsd	-56(%rbp), %xmm0, %xmm0
	vmovsd	(%rsi), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

	addq	$8, %r10
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jnz	.Lx_scalar

	#
	# w[i] += alpha * sum_j(A[i,j] * x[j])
	#
.Lw_setup:
	movq	16(%rbp), %r15			# w cursor
	movq	24(%rbp), %r14			# x base
	movq	%r13, %r9			# A cursor
	movq	%r12, %rbx			# rows remaining

	.p2align 4
.Lw_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r14, %r10			# x cursor
	movq	%r12, %rax			# columns remaining

	cmpq	$4, %rax
	jb	.Lw_horizontal_sum

	.p2align 4
.Lw_vector:
	vmovupd	(%r9), %ymm1
	vmovupd	(%r10), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lw_vector

.Lw_horizontal_sum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rax, %rax
	jz	.Lw_finish_row

.Lw_tail:
	vmovsd	(%r9), %xmm1
	vmulsd	(%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %r9
	addq	$8, %r10
	decq	%rax
	jnz	.Lw_tail

.Lw_finish_row:
	vmulsd	-48(%rbp), %xmm0, %xmm0
	vaddsd	(%r15), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)

	addq	$8, %r15
	decq	%rbx
	jnz	.Lw_row

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
