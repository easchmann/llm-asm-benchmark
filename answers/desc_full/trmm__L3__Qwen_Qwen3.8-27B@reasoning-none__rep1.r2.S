	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments (System V):
	#   %rdi = m
	#   %rsi = n
	#   %xmm0 = alpha
	#   %rdx = A (const double*)
	#   %rcx = B (double*)
	#
	# We need to preserve callee-saved registers:
	#   rbx, r12, r13, r14, r15
	#
	# Save them
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	movq	%rdi, %r12		# m in r12
	movq	%rsi, %r13		# n in r13
	movsd	%xmm0, %xmm15		# alpha in xmm15
	movq	%rdx, %r14		# A pointer in r14
	movq	%rcx, %r15		# B pointer in r15

	# i = 0
	xorq	%rax, %rax		# i = 0

.Louter_loop:
	cmpq	%r12, %rax
	jge	.Ldone_outer		# if i >= m, done

	# Compute pointer to row i of B: &B[i*n]
	movq	%rax, %r8
	imulq	%r13, %r8		# r8 = i * n
	leaq	(%r15, %r8, 8), %r8	# r8 = &B[i][0]

	# j starts at i+1
	movq	%rax, %rbx
	addq	$1, %rbx		# j = i + 1

.Lj_loop:
	cmpq	%r12, %rbx
	jge	.Lscale_row		# if j >= m, go to scaling

	# factor = A[j*m + i]
	movq	%rbx, %r9
	imulq	%r12, %r9		# r9 = j * m
	addq	%rax, %r9		# r9 = j*m + i
	movsd	(%r14, %r9, 8), %xmm0	# xmm0 = A[j][i]

	# Pointer to row j of B: &B[j*n]
	movq	%rbx, %r10
	imulq	%r13, %r10		# r10 = j * n
	leaq	(%r15, %r10, 8), %r10	# r10 = &B[j][0]

	# For each k from 0 to n-1: B[i][k] += xmm0 * B[j][k]
	movq	%r13, %rdx		# count = n
	xorq	%rcx, %rcx		# k = 0

.Lk_loop:
	testq	%rdx, %rdx
	jz	.Lk_done

	movsd	(%r10, %rcx, 8), %xmm2	# xmm2 = B[j][k]
	mulsd	%xmm0, %xmm2			# xmm2 = factor * B[j][k]
	movsd	(%r8, %rcx, 8), %xmm3		# xmm3 = B[i][k]
	addsd	%xmm2, %xmm3			# xmm3 = B[i][k] + factor*B[j][k]
	movsd	%xmm3, (%r8, %rcx, 8)		# B[i][k] = xmm3

	addq	$1, %rcx
	decq	%rdx
	jmp	.Lk_loop

.Lk_done:
	addq	$1, %rbx		# j++
	jmp	.Lj_loop

.Lscale_row:
	# Scale row i of B by alpha
	movq	%r13, %rdx		# count = n
	xorq	%rcx, %rcx		# k = 0

.Lscale_loop:
	testq	%rdx, %rdx
	jz	.Lscale_done

	movsd	(%r8, %rcx, 8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r8, %rcx, 8)

	addq	$1, %rcx
	decq	%rdx
	jmp	.Lscale_loop

.Lscale_done:
	addq	$1, %rax		# i++
	jmp	.Louter_loop

.Ldone_outer:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
