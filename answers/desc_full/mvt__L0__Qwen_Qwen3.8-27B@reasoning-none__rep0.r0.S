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

	movq	%rdi, %r10		# r10 = n
	movq	%rsi, %r11		# r11 = x1
	movq	%rdx, %r12		# r12 = x2
	movq	%rcx, %r13		# r13 = y_1
	movq	%r8,  %r14		# r14 = y_2
	movq	%r9,  %r15		# r15 = A

	# First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
	# i from 0 to n-1
	movq	$0, %rax		# rax = i
	movq	%r10, %rbx		# rbx = n (for outer loop bound)

loop_i1:
	cmpq	%r10, %rax
	jge	.Ldone_first	# if i >= n, done

	# For this i, compute sum over j of A[i*n+j] * y_1[j]
	# Accumulate in xmm0
	pxor	%xmm0, %xmm0	# sum = 0.0

	movq	%rax, %rcx		# rcx = i
	mulq	%r10, %rcx		# rcx = i * n

	# ptr to A[i*n]
	leaq	(%r15, %rcx, 8), %rdi	# rdi = &A[i*n]

	# j from 0 to n-1
	movq	$0, %rdx		# rdx = j

loop_j1:
	cmpq	%r10, %rdx
	jge	.Lend_j1	# if j >= n, done

	# Load A[i*n+j]
	movsd	(%rdi), %xmm1
	# Load y_1[j]
	movsd	(%r13, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	addq	$8, %rdi
	jmp	.Lloop_j1

.Lend_j1:
	# x1[i] += sum
	movsd	(%r11, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r11, %rax, 8)

	addq	$1, %rax
	jmp	.Lloop_i1

.Ldone_first:
	# Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
	movq	$0, %rax		# rax = i

loop_i2:
	cmpq	%r10, %rax
	jge	.Ldone_second	# if i >= n, done

	# For this i, compute sum over j of A[j*n+i] * y_2[j]
	pxor	%xmm0, %xmm0	# sum = 0.0

	movq	$0, %rdx		# rdx = j

loop_j2:
	cmpq	%r10, %rdx
	jge	.Lend_j2	# if j >= n, done

	# A[j*n + i]
	# addr = A + (j*n + i)*8
	movq	%rdx, %rcx		# rcx = j
	mulq	%r10, %rcx		# rcx = j * n
	addq	%rax, %rcx		# rcx = j*n + i
	leaq	(%r15, %rcx, 8), %rdi	# rdi = &A[j*n+i]

	# Load A[j*n+i]
	movsd	(%rdi), %xmm1
	# Load y_2[j]
	movsd	(%r14, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	jmp	.Lloop_j2

.Lend_j2:
	# x2[i] += sum
	movsd	(%r12, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12, %rax, 8)

	addq	$1, %rax
	jmp	.Lloop_i2

.Ldone_second:
	ret

.Lloop_j1:
	cmpq	%r10, %rdx
	jge	.Lend_j1

	# Load A[i*n+j]
	movsd	(%rdi), %xmm1
	# Load y_1[j]
	movsd	(%r13, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	addq	$8, %rdi
	jmp	.Lloop_j1

.Lloop_j2:
	cmpq	%r10, %rdx
	jge	.Lend_j2

	# A[j*n + i]
	movq	%rdx, %rcx		# rcx = j
	mulq	%r10, %rcx		# rcx = j * n
	addq	%rax, %rcx		# rcx = j*n + i
	leaq	(%r15, %rcx, 8), %rdi	# rdi = &A[j*n+i]

	# Load A[j*n+i]
	movsd	(%rdi), %xmm1
	# Load y_2[j]
	movsd	(%r14, %rdx, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	addq	$1, %rdx
	jmp	.Lloop_j2

	.section	.note.GNU-stack,"",@progbits
