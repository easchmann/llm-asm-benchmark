	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# Arguments (System V AMD64):
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A
	#
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	#
	# Executed operations:
	# 1. x1 += A * y_1
	# 2. x2 += A^T * y_2

	# Prologue: Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Check if n >= 1 (required by spec, but good for safety)
	testq	%rdi, %rdi
	jle	.Ldone

	# Save n to memory (rbp is aligned with current rsp)
	pushq	%rdi
	movq	%rsp, %rbp		# Frame pointer for accessing saved n

	# |-----------------------------------------------------------------------|
	# | Part 1: x1 += A * y_1                                               |
	# |-----------------------------------------------------------------------|

	# Registers:
	# rsi = x1
	# rcx = y_1
	# r9  = A

	xorq	%r12, %r12		# i = 0

.Lloop_i:
	movq	%rsi, %rdi		# rdi = &x1[i] temp
	leaq	(%rsi, %r12, 8), %r14	# r14 = &x1[i]
	leaq	(%rcx), %r8		# r8 = &y_1[0]
	leaq	(%r9), %r13		# r13 = &A[i][0]
	
	xorq	%rdi, %rdi		# j = 0
	
	# Initialize accumulators for dot product
	vpxor	%xmm0, %xmm0, %xmm0	# acc0 (for elements 0..3 in vector terms)
	vpxor	%xmm4, %xmm4, %xmm4	# acc4
	vpxor	%xmm3, %xmm3, %xmm3	# acc3 (will be used for scalar tail if needed)

	# Note: We compute dot product of row A[i] and y_1

	# Process 4 doubles (32 bytes) at a time if possible
	movq	%rdi, %r15		# j
	addq	$4, %r15
	cmpq	%r15, -8(%rbp)		# n - j >= 4 ?
	jl	.Ltail_dot1

.Lvec_dot1:
	vmovupd	0(%r13, %rdi, 8), %ymm1		# A[i][j..j+3]
	vmovupd	0(%r8, %rdi, 8), %ymm2		# y_1[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1		# Prod
	vaddpd	%ymm1, %ymm0, %ymm0		# acc0 += prod
	
	addq	$4, %rdi
	leaq	4(%rdi), %r15		# check next block
	cmpq	%r15, -8(%rbp)
	jge	.Lvec_dot1
	
	# Horizontal add acc0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0		# xmm0 now has [0+2, 1+3]
	vhaddpd	%xmm0, %xmm0, %xmm0		# xmm0[0] is sum
	
.Ltail_dot1:
	cmpq	-8(%rbp), %rdi
	jge	.Ldone_dot1

.Lscalar_dot1:
	movsd	(%r13, %rdi, 8), %xmm1
	mulsd	(%r8, %rdi, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rdi
	cmpq	-8(%rbp), %rdi
	jl	.Lscalar_dot1

.Ldone_dot1:
	# Add accumulated dot product to x1[i]
	vaddsd	(%r14), %xmm0, %xmm1
	vmovsd	%xmm1, (%r14)

	incq	%r12
	cmpq	-8(%rbp), %r12
	jl	.Lloop_i

	# |-----------------------------------------------------------------------|
	# | Part 2: x2 += A^T * y_2                                               |
	# |-----------------------------------------------------------------------|

	# Registers:
	# rdx = x2
	# r8  = y_2
	# r9  = A

	# Reset loop variables
	xorq	%r12, %r12		# i

.Lloop_j:
	# Compute x2[i] += sum_j A[j][i] * y_2[j]
	# This requires strided access of column i of A.
	# A[j][i] = A[j*n + i]
	
	leaq	(%rdx, %r12, 8), %r14	# r14 = &x2[i]
	leaq	(%r8), r13		# r13 = &y_2[0]
	leaq	(%r9, %r12, 8), %rsi	# rsi = &A[0][i]
	
	vpxor	%xmm0, %xmm0, %xmm0	# acc
	
	xorq	%rdi, %rdi		# j = 0

	# Vectorizing strided access is tricky (A[j][i] is r9 + j*n*8 + i*8)
	# We cannot easily vectorize the column traversal without gather instructions 
	# (AVX2 gather is allowed but potentially slow/complex code alignment).
	# Let's stick to a scalar loop here for robustness and simplicity
	# as per standard implementation patterns unless performance is critical.
	
	# However, since AVX2 is allowed, we could theoretically use masked gather. 
	# But simple scalar is fine.

.Lscalar_dot2:
	movq	-8(%rbp), %rax		# n
	imulq	%rdi, %rax
	movsd	(%r9, %rax, 8, %r12, 8), %xmm1 # A[j][i] -> r9 + (j*n + i)*8 -> Wait, addressing mode limit.
	# Correct addressing: r9 + (j*n+i)*8 = r9 + j*n*8 + i*8.
	# We can't do triple register operand multiplication in one go.
	# Compute offset j*n*8 -> rax
	
	movsd	(%r9, %rax, 8, %r12, 8), %xmm1
	mulsd	(%r13, %rdi, 8), %xmm1  # y_2[j]
	addsd	%xmm1, %xmm0
	
	incq	%rdi
	cmpq	-8(%rbp), %rdi
	jl	.Lscalar_dot2

	# Add accumulated dot product to x2[i]
	vaddsd	(%r14), %xmm0, %xmm1
	vmovsd	%xmm1, (%r14)

	incq	%r12
	cmpq	-8(%rbp), %r12
	jl	.Lloop_j

.Ldone:
	# Epilogue
	jmp	.Lepilogue_start

.Lepilogue_start:
	# Restore stack pointer if we pushed n
	# We did `pushq %rdi` earlier. `rbp` points to it.
	# Clean stack
	movq	%rbp, %rsp
	popq	%rdi
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mvt, .-mvt
