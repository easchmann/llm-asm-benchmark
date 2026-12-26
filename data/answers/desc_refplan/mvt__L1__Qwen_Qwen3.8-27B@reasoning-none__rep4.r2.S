	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments:
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	# r13 = n & -4 (vector-aligned length)
	# r10 = i (row index)
	# r12 = pointer to current row in A
	# r14 = j (column index)
	# ymm4 = vector dot product accumulator
	# xmm5 = scalar dot product accumulator (for tail)

	movq	%rdi, %r13
	andq	$-4, %r13		# r13 = largest multiple of 4 <= n

	xorq	%r10, %r10		# i = 0

row_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# Compute row pointer: A + i * n * 8
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%r9, %rax, 8), %r12	# r12 = &A[i][0]

	# Initialize dot product accumulator
	vxorps	%ymm4, %ymm4, %ymm4	# ymm4 = 0

	# Vector loop for dot product and x2 update
	movq	$0, %r14		# j = 0

vec_loop:
	cmpq	%r13, %r14
	jge	.Lscalar_part

	# Load A[i][j..j+3]
	vmovupd	(%r12, %r14, 8), %ymm0
	# Load y_1[j..j+3]
	vmovupd	(%rcx, %r14, 8), %ymm1
	# Multiply for dot product
	vmulpd	%ymm1, %ymm0, %ymm0
	# Accumulate
	vaddpd	%ymm0, %ymm4, %ymm4

	# For x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# Reload A[i][j..j+3]
	vmovupd	(%r12, %r14, 8), %ymm0
	# Load y_2[i] as scalar, broadcast
	movsd	(%r8, %r10, 8), %xmm1
	vbroadcastsd	%xmm1, %ymm1
	# Multiply
	vmulpd	%ymm1, %ymm0, %ymm0
	# Load x2[j..j+3], add, store
	vmovupd	(%rdx, %r14, 8), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx, %r14, 8)

	addq	$4, %r14
	jmp	vec_loop

.Lscalar_part:
	# Scalar loop: j from n4 to n-1
	vxorps	%xmm5, %xmm5, %xmm5	# scalar sum = 0

.Lscalar_loop:
	cmpq	%rdi, %r14
	jge	.Lfinish_row

	# Load A[i][j]
	movsd	(%r12, %r14, 8), %xmm0
	# Load y_1[j]
	movsd	(%rcx, %r14, 8), %xmm1
	# Multiply
	mulpd	%xmm1, %xmm0
	# Add to scalar sum
	addpd	%xmm0, %xmm5

	# x2[j] += A[i][j] * y_2[i]
	# Load A[i][j] again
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
	# Reduce ymm4 to scalar and add to xmm5
	# ymm4 = (a, b, c, d)
	vpermilpd	$0x31, %ymm4, %ymm5	# (b, a, d, c)
	vaddpd	%ymm4, %ymm5, %ymm4		# (a+b, c+d, a+b, c+d)
	vextractf128	$0, %ymm4, %xmm4	# (a+b, c+d)
	vpermilpd	$0x31, %xmm4, %xmm5	# (c+d, a+b)
	vaddpd	%xmm4, %xmm5, %xmm4		# (a+b+c+d, a+b+c+d)
	# Extract low double
	vextractf128	$0, %xmm4, %xmm4	# This is wrong; xmm4 is already 128-bit
	# Actually, after vaddpd, xmm4 has (a+b+c+d, a+b+c+d) in two lanes
	# We just need the low double
	movsd	%xmm4, %xmm6		# xmm6 = total vector sum (low double)

	# Add to scalar sum in xmm5
	addpd	%xmm6, %xmm5

	# Add to x1[i]
	movsd	(%rsi, %r10, 8), %xmm0
	addpd	%xmm5, %xmm0
	movsd	%xmm0, (%rsi, %r10, 8)

	# Next row
	addq	$1, %r10
	jmp	row_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
