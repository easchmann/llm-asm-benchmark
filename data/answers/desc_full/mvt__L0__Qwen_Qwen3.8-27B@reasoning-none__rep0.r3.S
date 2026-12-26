	.text
	.globl	mvt
	.type	mvt, @function

mvt:
	# Arguments:
	# %rdi = n
	# %rsi = x1 (double *)
	# %rdx = x2 (double *)
	# %rcx = y_1 (const double *)
	# %r8  = y_2 (const double *)
	# %r9  = A (const double *)

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Store arguments in callee-saved registers for convenience
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	# r9 = A, we'll use r9 throughout

	# First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
	# i from 0 to n-1
	movq	$0, %rax		# rax = i

.Lloop_i1:
	cmpq	%r12, %rax
	jge	.Ldone_first	# if i >= n, done

	# For this i, compute sum over j of A[i*n+j] * y_1[j]
	# Accumulate in xmm0
	pxor	%xmm0, %xmm0	# sum = 0.0

	movq	%rax, %rcx		# rcx = i
	imulq	%r12, %rcx		# rcx = i * n

	# ptr to A[i*n]
	leaq	(%r9, %rcx, 8), %rdi	# rdi = &A[i*n]

	# j from 0 to n-1
	movq	$0, %rdx		# rdx = j

.Lloop_j1:
	cmpq	%r12, %rdx
	jge	.Lend_j1	# if j >= n, done

	# Load A[i*n+j]
	movsd	(%rdi), %xmm1
	# Load y_1[j]
	movsd	(%r15, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	addq	$8, %rdi
	jmp	.Lloop_j1

.Lend_j1:
	# x1[i] += sum
	movsd	(%r13, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %rax, 8)

	addq	$1, %rax
	jmp	.Lloop_i1

.Ldone_first:
	# Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
	movq	$0, %rax		# rax = i

.Lloop_i2:
	cmpq	%r12, %rax
	jge	.Ldone_second	# if i >= n, done

	# For this i, compute sum over j of A[j*n+i] * y_2[j]
	# Accumulate in xmm0
	pxor	%xmm0, %xmm0	# sum = 0.0

	# j from 0 to n-1
	movq	$0, %rdx		# rdx = j

.Lloop_j2:
	cmpq	%r12, %rdx
	jge	.Lend_j2	# if j >= n, done

	# A[j*n + i]
	# addr = A + (j*n + i)*8
	movq	%rdx, %rcx		# rcx = j
	imulq	%r12, %rcx		# rcx = j * n
	addq	%rax, %rcx		# rcx = j*n + i
	leaq	(%r9, %rcx, 8), %rdi	# rdi = &A[j*n+i]

	# Load A[j*n+i]
	movsd	(%rdi), %xmm1
	# Load y_2[j]
	movsd	(%rbx, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	jmp	.Lloop_j2

.Lend_j2:
	# x2[i] += sum
	movsd	(%r14, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r14, %rax, 8)

	addq	$1, %rax
	jmp	.Lloop_i2

.Ldone_second:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section	.note.GNU-stack,"",@progbits
