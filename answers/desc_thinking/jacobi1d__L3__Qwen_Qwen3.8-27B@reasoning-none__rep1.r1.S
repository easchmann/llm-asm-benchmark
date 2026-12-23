	.globl	jacobi1d
	.text
	.align 16
	.type	jacobi1d, @function
jacobi1d:
	# System V x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B
	# Save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# %rbx = tsteps
	movq	%rdi, %rbx
	# %r12 = n
	movq	%rsi, %r12
	# %r13 = A
	movq	%rdx, %r13
	# %r14 = B
	movq	%rcx, %r14

	# If tsteps <= 0, nothing to do (though tsteps >= 1 guaranteed)
	cmpq	$0, %rbx
	jle	.Ldone_outer

.Louter_loop:
	# --- Pass 1: Compute interior of B from A ---
	# For i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	
	# %r13 = A base, %r14 = B base, %r12 = n
	# Set up pointers and counter
	movq	%r13, %rax		# %rax = &A[0]
	addq	$8, %rax		# %rax = &A[1]
	movq	%r14, %rcx		# %rcx = &B[0]
	addq	$8, %rcx		# %rcx = &B[1]
	movq	%r12, %rdx		# %rdx = n
	subq	$2, %rdx		# %rdx = n-2 = number of interior elements

	cmpq	$0, %rdx
	jle	.Ldone_pass1

	# Pre-load constant 1/3 for repeated use
	# 1/3 in double = 0x3FE5555555555555
	movq	$0x3FE5555555555555, %xmm0

.Lpass1_loop:
	# %rax points to A[i], %rcx points to B[i]
	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%rax), %xmm1	# A[i-1]
	movsd	(%rax), %xmm2		# A[i]
	movsd	8(%rax), %xmm3		# A[i+1]
	addsd	%xmm2, %xmm1		# A[i-1] + A[i]
	addsd	%xmm3, %xmm1		# + A[i+1]
	mulsd	%xmm0, %xmm1		# * (1/3)
	movsd	%xmm1, (%rcx)		# B[i] = result
	addq	$8, %rax			# advance to A[i+1]
	addq	$8, %rcx			# advance to B[i+1]
	decq	%rdx
	jne	.Lpass1_loop

.Ldone_pass1:
	# --- Pass 2: Compute interior of A from B ---
	# For i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	%r14, %rax		# %rax = &B[0]
	addq	$8, %rax		# %rax = &B[1]
	movq	%r13, %rcx		# %rcx = &A[0]
	addq	$8, %rcx		# %rcx = &A[1]
	movq	%r12, %rdx		# %rdx = n
	subq	$2, %rdx		# %rdx = n-2

	cmpq	$0, %rdx
	jle	.Ldone_pass2

	# Pre-load constant 1/3 again (xmm0 may have been clobbered? No, we used xmm1-3)
	# But to be safe, reload
	movq	$0x3FE5555555555555, %xmm0

.Lpass2_loop:
	# %rax points to B[i], %rcx points to A[i]
	movsd	-8(%rax), %xmm1	# B[i-1]
	movsd	(%rax), %xmm2		# B[i]
	movsd	8(%rax), %xmm3		# B[i+1]
	addsd	%xmm2, %xmm1		# B[i-1] + B[i]
	addsd	%xmm3, %xmm1		# + B[i+1]
	mulsd	%xmm0, %xmm1		# * (1/3)
	movsd	%xmm1, (%rcx)		# A[i] = result
	addq	$8, %rax			# advance to B[i+1]
	addq	$8, %rcx			# advance to A[i+1]
	decq	%rdx
	jne	.Lpass2_loop

.Ldone_pass2:
	# Decrement tsteps
	decq	%rbx
	jne	.Louter_loop

.Ldone_outer:
	# Restore callee-saved registers
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d
