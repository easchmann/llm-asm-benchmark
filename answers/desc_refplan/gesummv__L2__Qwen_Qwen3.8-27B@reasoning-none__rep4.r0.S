	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments:
	# rdi = n
	# rsi = A (row-major n x n)
	# rdx = B (row-major n x n)
	# rcx = tmp
	# r8 = x
	# r9 = y
	# xmm0 = alpha
	# xmm1 = beta

	# Save n
	movq	%rdi, %r10	# r10 = n (outer loop limit)
	# Compute n_aligned = n & -4 for vector loop
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n_aligned
	# If n < 4, rax could be 0, which is fine (vector loop won't execute)

	# r11 will be row index i
	movq	$0, %r11		# i = 0

	# Pointers to current rows
	movq	%rsi, %rbx		# rbx = A current row pointer
	movq	%rdx, %r12		# r12 = B current row pointer

row_loop:
	# Check if i < n
	cmpq	%r10, %r11
	je	.end_outer

	# Clear accumulators
	vxorps	%ymm2, %ymm2, %ymm2	# ymm2 = A sum
	vxorps	%ymm3, %ymm3, %ymm3	# ymm3 = B sum

	# j = 0, vector loop
	movq	$0, %r13		# j = 0

	# Vector part: process 4 doubles at a time
	# Loop while j < n_aligned
vec_loop:
	cmpq	%rax, %r13
	je	.vec_done

	# Load x[j..j+3]
	# x pointer is r8, offset = 8*j
	lea	(%r8, %r13, 8), %r14
	vmovupd	(%r14), %ymm4	# ymm4 = x[j..j+3]

	# Load A[j..j+3] from current row
	lea	(%rbx, %r13, 8), %r15
	vmovupd	(%r15), %ymm5	# ymm5 = A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5	# ymm5 = A * x
	vaddpd	%ymm5, %ymm2, %ymm2	# ymm2 += A*x

	# Load B[j..j+3] from current row
	lea	(%r12, %r13, 8), %r15
	vmovupd	(%r15), %ymm5	# ymm5 = B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5	# ymm5 = B * x
	vaddpd	%ymm5, %ymm3, %ymm3	# ymm3 += B*x

	addq	$4, %r13		# j += 4
	jmp	vec_loop

vec_done:
	# Scalar part for remaining columns
	cmpq	%r10, %r13
	je	.scalar_done

scalar_loop:
	cmpq	%r10, %r13
	je	.scalar_done

	# Load x[j]
	lea	(%r8, %r13, 8), %r14
	vmovsd	(%r14), %xmm4	# xmm4 = x[j]

	# Load A[i][j]
	lea	(%rbx, %r13, 8), %r15
	vmovsd	(%r15), %xmm5	# xmm5 = A[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = A*x
	vaddsd	%xmm5, %xmm2, %xmm2	# ymm2 += A*x (only low qword, but that's fine)

	# Load B[i][j]
	lea	(%r12, %r13, 8), %r15
	vmovsd	(%r15), %xmm5	# xmm5 = B[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = B*x
	vaddsd	%xmm5, %xmm3, %xmm3	# ymm3 += B*x

	addq	$1, %r13
	jmp	scalar_loop

scalar_done:
	# Reduce ymm2 (A sum) to scalar in xmm2
	# ymm2 = [a0, a1, a2, a3]
	# Sum: (a0+a1) + (a2+a3)
	movapd	%ymm2, %ymm5
	pslldq	$8, %ymm5		# ymm5 = [0, a0, a1, a2]
	addpd	%ymm2, %ymm5		# ymm5 = [a0+a1, a2+a3, ?, ?]
	pslldq	$8, %ymm5		# ymm5 = [0, 0, a0+a1, a2+a3]
	addpd	%ymm5, %ymm2		# ymm2 = [a0+a1+a2+a3, ?, ?, ?]
	# Now xmm2 (low 64 bits) has the A sum

	# Reduce ymm3 (B sum) to scalar in xmm3
	movapd	%ymm3, %ymm5
	pslldq	$8, %ymm5
	addpd	%ymm3, %ymm5
	pslldq	$8, %ymm5
	addpd	%ymm5, %ymm3
	# Now xmm3 (low 64 bits) has the B sum

	# tmp[i] = A sum (xmm2 low qword)
	lea	(%rcx, %r11, 8), %r14
	vmovsd	%xmm2, (%r14)

	# y[i] = alpha * A_sum + beta * B_sum
	# alpha is in xmm0, beta in xmm1
	# A_sum is in xmm2, B_sum is in xmm3
	# Compute alpha * A_sum
	vmovapd	%xmm2, %xmm5		# xmm5 = A_sum
	vmulsd	%xmm0, %xmm5, %xmm5	# xmm5 = alpha * A_sum
	# Compute beta * B_sum
	vmulsd	%xmm1, %xmm3, %xmm3	# xmm3 = beta * B_sum
	# Add
	vaddsd	%xmm3, %xmm5, %xmm5	# xmm5 = result
	# Store to y[i]
	lea	(%r9, %r11, 8), %r14
	vmovsd	%xmm5, (%r14)

	# Advance to next row
	addq	%r10, %rax		# We'll use n to compute row stride
	# Actually, row stride = 8 * n
	# Advance rbx and r12 by 8 * n
	# We need 8*n, let's compute it
	# We can use imul or lea
	movq	%r10, %r15
	imulq	$8, %r15		# r15 = 8 * n
	addq	%r15, %rbx		# rbx += 8*n
	addq	%r15, %r12		# r12 += 8*n

	addq	$1, %r11		# i++
	jmp	row_loop

.end_outer:
	vzeroupper
	ret

	.size gesummv, .-gesummv
