	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V):
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Set up
	movq	%rdi, %r13
	andq	$-4, %r13		# r13 = largest multiple of 4 <= n (vector length)
	xorq	%r10, %r10		# i = 0 (row index)
	movq	%rdi, %r15		# r15 = n (for convenience)

row_loop:
	cmpq	%r15, %r10
	jge	.Ldone

	# Compute row pointer: A + i * n * 8
	movq	%r10, %rax
	imulq	%r15, %rax
	leaq	(%r9, %rax, 8), %r12	# r12 = &A[i][0]

	# Initialize dot product accumulator
	vxorps	%ymm4, %ymm4, %ymm4	# ymm4 = 0

	# Broadcast y_2[i] into ymm3 once per row
	movsd	(%r8, %r10, 8), %xmm3
	vbroadcastsd	%xmm3, %ymm3

	# Vector loop for j from 0 to n4-1, step 4
	movq	$0, %r14

vec_loop:
	cmpq	%r13, %r14
	jge	.Lscalar_part

	# Load A[i][j..j+3]
	vmovupd	(%r12, %r14, 8), %ymm0
	# Load y_1[j..j+3]
	vmovupd	(%rcx, %r14, 8), %ymm1
	# Multiply for dot product
	vmulpd	%ymm1, %ymm0, %ymm0
	# Accumulate dot product
	vaddpd	%ymm0, %ymm4, %ymm4

	# For x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# Reload A[i][j..j+3]
	vmovupd	(%r12, %r14, 8), %ymm0
	# Multiply by y_2[i] (broadcast in ymm3)
	vmulpd	%ymm3, %ymm0, %ymm0
	# Load x2[j..j+3], add, store
	vmovupd	(%rdx, %r14, 8), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx, %r14, 8)

	addq	$4, %r14
	jmp	vec_loop

.Lscalar_part:
	# Scalar loop: j from n4 to n-1
	# We need to accumulate the scalar sum separately
	# Use xmm5 as scalar accumulator (lower double only)
	vxorps	%xmm5, %xmm5, %xmm5	# scalar sum = 0

.Lscalar_loop:
	cmpq	%r15, %r14
	jge	.Lfinish_row

	# Load A[i][j]
	movsd	(%r12, %r14, 8), %xmm0
	# Load y_1[j]
	movsd	(%rcx, %r14, 8), %xmm1
	# Multiply
	mulpd	%xmm1, %xmm0
	# Add to scalar sum (use only lower double)
	unpcklpd	%xmm0, %xmm0	# replicate lower double
	movlpd	%xmm0, %xmm5	# add to scalar sum (low double)

	# x2[j] += A[i][j] * y_2[i]
	# Reload A[i][j]
	movsd	(%r12, %r14, 8), %xmm0
	# Load y_2[i]
	movsd	(%r8, %r10, 8), %xmm1
	# Multiply
	mulpd	%xmm1, %xmm0
	# Load x2[j], add, store
	movsd	(%rdx, %r14, 8), %xmm2
	addpd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx, %r14, 8)

	addq	$1, %r14
	jmp	.Lscalar_loop

.Lfinish_row:
	# Reduce ymm4 to a scalar sum
	# ymm4 = (a, b, c, d) where these are 4 partial sums
	vpermilpd	$0x31, %ymm4, %ymm5	# (b, a, d, c)
	vaddpd	%ymm4, %ymm5, %ymm4		# (a+b, c+d, a+b, c+d)
	vextractf128	$0, %ymm4, %xmm4	# xmm4 = (a+b, c+d)
	vpermilpd	$0x31, %xmm4, %xmm5	# xmm5 = (c+d, a+b)
	vaddpd	%xmm4, %xmm5, %xmm4		# xmm4 = (a+b+c+d, a+b+c+d)
	# Extract the low double (the total vector sum)
	movlpd	%xmm4, %xmm6		# xmm6 = low double = a+b+c+d

	# Add vector sum to scalar sum
	addpd	%xmm6, %xmm5

	# x1[i] += total sum
	movsd	(%rsi, %r10, 8), %xmm0
	addsd	%xmm5, %xmm0
	movsd	%xmm0, (%rsi, %r10, 8)

	# Next row
	addq	$1, %r10
	jmp	row_loop

.Ldone:
	vzeroupper

	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.size mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
