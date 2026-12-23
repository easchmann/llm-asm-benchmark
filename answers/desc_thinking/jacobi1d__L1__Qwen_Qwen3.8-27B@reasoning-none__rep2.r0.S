	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	# Function: void jacobi1d(long tsteps, long n, double *A, double *B)
	# Calling convention (System V x86-64):
	#   rdi = tsteps
	#   rsi = n
	#   rdx = A (pointer)
	#   rcx = B (pointer)
	#
	# We update A[1..n-2] and B[1..n-2] in place.
	# A and B do not overlap. n >= 3, tsteps >= 1.
	#
	# Each outer iteration:
	#   For i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	#   For i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3

jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rbx  # extra slot for alignment if needed? Let's see.
	# Actually, let's just save what we need.
	# Let me restructure the pushes.

	# Pop the extra push
	popq	%rbx

	# Save callee-saved registers we'll use
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save rdi (tsteps), rsi (n), rdx (A), rcx (B)
	movq	%rdi, %r12   # r12 = tsteps
	movq	%rsi, %r13   # r13 = n
	movq	%rdx, %r14   # r14 = A
	movq	%rcx, %r15   # r15 = B

	# We need to compute (x + y + z) / 3.0
	# Use scalar SSE2/AVX for simplicity since n is runtime and small cases are possible.
	# But for performance, we can use vectorized approach. Let's do a clean scalar-first
	# implementation that handles the general case correctly.

	# Constant: 1/3 in double
	# We'll load it each time or use a register. Let's use xmm0 for 1/3.

	# We'll use:
	#   rax = loop counter for tsteps
	#   rbx = inner loop index i
	#   r8 = A + i*8
	#   r9 = B + i*8
	#   r10 = A + (i-1)*8
	#   r11 = A + (i+1)*8

	# Let me restructure with clear variable usage:
	#   r12 = tsteps
	#   r13 = n
	#   r14 = A
	#   r15 = B
	#   rax = outer loop counter (starts at 0, goes to tsteps-1)
	#   rbx = i (starts at 1, goes to n-2)
	#   rdi = A[i] address (we can compute)
	#   rsi = B[i] address

	# Load 1/3.0 into a YMM register or use movsd
	# Let's use:
	#   %xmm5 = 1.0/3.0

	# We'll use these registers in inner loops:
	#   %xmm0, %xmm1, %xmm2 for loading A[i-1], A[i], A[i+1]
	#   %xmm3 for sum
	#   %xmm4 for result after multiply
	#   %xmm5 = 1/3.0 (keep constant)

	# Actually, let's use:
	#   %ymm0, %ymm1, %ymm2 if we go vectorized, but scalar is safer for arbitrary n.

	# Let's do scalar for correctness and simplicity.

	# Load 1/3 into %xmm5
	movsd	.LLC0(%rip), %xmm5  # 1/3.0

	# rax = 0 (outer loop counter)
	movq	$0, %rax

.Louter_start:
	# Check if rax < r12 (tsteps)
	cmpq	%r12, %rax
	jge	.Ldone_outer

	# Inner loop 1: compute B[i] for i = 1 to n-2
	movq	$1, %rbx        # i = 1
	movq	%r14, %r8       # r8 = A
	movq	%r15, %r9       # r9 = B
	# We'll compute addresses: A[i-1], A[i], A[i+1], B[i]
	# A[i] = r8 + i*8, A[i-1] = r8 + (i-1)*8, A[i+1] = r8 + (i+1)*8
	# B[i] = r9 + i*8

.Linner1:
	# Compute A[i] = r8 + rbx*8
	# A[i-1] = r8 + (rbx-1)*8
	# A[i+1] = r8 + (rbx+1)*8
	# B[i] = r9 + rbx*8

	# Load A[i-1]
	movq	%rbx, %rax
	decq	%rax
	leaq	(%r8,%rax,8), %rax   # rax = A[i-1] address
	movsd	(%rax), %xmm0

	# Load A[i]
	movq	%rbx, %rax
	leaq	(%r8,%rax,8), %rax   # rax = A[i] address
	movsd	(%rax), %xmm1

	# Load A[i+1]
	movq	%rbx, %rax
	incq	%rax
	leaq	(%r8,%rax,8), %rax   # rax = A[i+1] address
	movsd	(%rax), %xmm2

	# Compute sum = xmm0 + xmm1 + xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# Multiply by 1/3
	mulsd	%xmm5, %xmm0

	# Store to B[i]
	movq	%rbx, %rax
	leaq	(%r9,%rax,8), %rax   # rax = B[i] address
	movsd	%xmm0, (%rax)

	# Increment i
	incq	%rbx

	# Check if i <= n-2 (i.e., i < n-1)
	movq	%r13, %rax
	decq	%rax                  # rax = n-1
	cmpq	%rax, %rbx
	jle	.Linner1

	# Inner loop 2: compute A[i] for i = 1 to n-2
	movq	$1, %rbx
	movq	%r14, %r8       # r8 = A
	movq	%r15, %r9       # r9 = B

.Linner2:
	# Load B[i-1]
	movq	%rbx, %rax
	decq	%rax
	leaq	(%r9,%rax,8), %rax   # rax = B[i-1] address
	movsd	(%rax), %xmm0

	# Load B[i]
	movq	%rbx, %rax
	leaq	(%r9,%rax,8), %rax   # rax = B[i] address
	movsd	(%rax), %xmm1

	# Load B[i+1]
	movq	%rbx, %rax
	incq	%rax
	leaq	(%r9,%rax,8), %rax   # rax = B[i+1] address
	movsd	(%rax), %xmm2

	# Compute sum
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0

	# Multiply by 1/3
	mulsd	%xmm5, %xmm0

	# Store to A[i]
	movq	%rbx, %rax
	leaq	(%r8,%rax,8), %rax   # rax = A[i] address
	movsd	%xmm0, (%rax)

	# Increment i
	incq	%rbx

	# Check if i <= n-2
	movq	%r13, %rax
	decq	%rax
	cmpq	%rax, %rbx
	jle	.Linner2

	# Increment outer loop counter
	incq	%rax

	jmp	.Louter_start

.Ldone_outer:
	# Restore registers
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
.LLC0:
	# 1/3.0 as double = 0.3333333333333333...
	# IEEE 754 double for 1/3: 0x3FD5555555555555
	.quad	0x3FD5555555555555

	.section	.note.GNU-stack,"",@progbits
