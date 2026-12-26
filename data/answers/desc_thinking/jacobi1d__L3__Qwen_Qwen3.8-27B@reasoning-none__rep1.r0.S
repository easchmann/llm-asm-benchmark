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
	le	.Ldone_outer

.Louter_loop:
	# --- Pass 1: Compute interior of B from A ---
	# For i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# 
	# Let interior count = n - 2
	# We'll process with scalar for simplicity and correctness,
	# but use unrolled loops for performance.
	# 
	# Start: i = 1, so we need A[0], A[1], A[2]
	# A pointer to A[0] is %r13. A[i] is at %r13 + 8*i
	# B pointer to B[0] is %r14. B[i] is at %r14 + 8*i

	movq	%r13, %r15		# %r15 = pointer to A[0]
	movq	%r14, %rbx		# We'll reuse, but need to save... let me use different regs
	# Actually, let me be more careful with registers.
	# %r13 = A base, %r14 = B base
	# %r12 = n
	# Let me use %rax as index or pointer

	# Pointer to A[1] for the middle element
	movq	%r13, %rax
	addq	$8, %rax		# %rax = &A[1]
	movq	%r14, %rcx		# %rcx = &B[1] (we'll write B[1], B[2], ..., B[n-2])
	movq	%r12, %rdx		# %rdx = n
	decq	%rdx			# %rdx = n-1
	decq	%rdx			# %rdx = n-2 = number of interior elements

	cmpq	$0, %rdx
	je	.Ldone_pass1

.Lpass1_loop:
	# Load A[i-1], A[i], A[i+1]
	# %rax points to A[i], where i starts at 1
	movsd	-8(%rax), %xmm0	# A[i-1]
	movsd	(%rax), %xmm1		# A[i]
	movsd	8(%rax), %xmm2		# A[i+1]
	addsd	%xmm1, %xmm0		# A[i-1] + A[i]
	addsd	%xmm2, %xmm0		# + A[i+1]
	# Divide by 3: multiply by (1/3)
	# We need the constant 1/3. Let's put it in a hardcoded way.
	# 1/3 = 0x3FE5555555555555
	movq	$0x3FE5555555555555, %xmm3
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, (%rcx)		# B[i] = result
	addq	$8, %rax			# advance to A[i+1]
	addq	$8, %rcx			# advance to B[i+1]
	decq	%rdx
	jne	.Lpass1_loop

.Ldone_pass1:
	# --- Pass 2: Compute interior of A from B ---
	# For i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	movq	%r14, %rax		# %rax = &B[1]
	addq	$8, %rax
	movq	%r13, %rcx		# %rcx = &A[1]
	addq	$8, %rcx
	movq	%r12, %rdx
	decq	%rdx
	decq	%rdx

	cmpq	$0, %rdx
	je	.Ldone_pass2

.Lpass2_loop:
	movsd	-8(%rax), %xmm0	# B[i-1]
	movsd	(%rax), %xmm1		# B[i]
	movsd	8(%rax), %xmm2		# B[i+1]
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movq	$0x3FE5555555555555, %xmm3
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, (%rcx)		# A[i] = result
	addq	$8, %rax
	addq	$8, %rcx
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
