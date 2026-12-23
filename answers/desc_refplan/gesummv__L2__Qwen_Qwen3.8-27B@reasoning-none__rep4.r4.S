	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V, x86-64):
	# rdi = n
	# rsi = A (row-major n x n)
	# rdx = B (row-major n x n)
	# rcx = tmp
	# r8  = x
	# r9  = y
	# xmm0 = alpha
	# xmm1 = beta

	movq	%rdi, %r10		# r10 = n
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4

	movq	$0, %r11		# r11 = i (row index)
	movq	%rsi, %rbx		# rbx = current A row pointer
	movq	%rdx, %r12		# r12 = current B row pointer

row_loop:
	cmpq	%r10, %r11
	je	.end_outer

	# Accumulators for this row (only low 128 bits will be used for the sum)
	vxorps	%xmm2, %xmm2, %xmm2	# xmm2 = 0 (A dot x partial)
	vxorps	%xmm3, %xmm3, %xmm3	# xmm3 = 0 (B dot x partial)

	# Vector part: process 4 columns at a time
	movq	$0, %r13		# r13 = j

vec_loop:
	cmpq	%rax, %r13
	je	.Lvec_done

	# Load x[j..j+3]
	lea	(%r8, %r13, 8), %r14
	vmovupd	(%r14), %xmm4		# xmm4 = x[j..j+3] (as 4 doubles, we only need 2 at a time but let's use 128-bit)

	# Actually, let me reconsider. We're using 128-bit registers.
	# Let's load two doubles at a time instead, or just do 4 scalar adds.
	# Since n can be small, let's just do scalar additions in the vector loop too.
	# But wait, we can still use vector instructions for the 4 elements.
	# Let me think about this differently.

	# Actually, let me simplify: use 128-bit vectors and process 2 doubles at a time.
	# Or better yet, let's just do the dot product with scalar adds since the vectors
	# are 1D and we need to reduce to a scalar anyway.

	# Let me rewrite this more carefully with 128-bit operations.
	# Process 2 doubles at a time in the "vector" part.

	# Actually, let me just do a simple scalar loop for the entire dot product.
	# The vectorization with 256-bit was causing issues. Let's keep it simple.

	jmp	.Lscalar_start

.Lvec_done:
	# This path is now unused, but let's fall through to scalar

.Lscalar_start:
	# Scalar dot product for all n columns
	# We already have r13 starting from where we left off, but let's restart for clarity
	# Actually, we haven't done anything in the vec_loop yet because we jumped away.
	# Let me fix the approach: do all additions in scalar mode.

.Lscalar_done_vec:
	# This label is here for compatibility, but we handle everything below

	# The scalar loop below will handle all columns from r13 to n-1
	# But we need to make sure r13 is correct. Since we jumped from vec_loop to .Lscalar_start
	# without updating r13, r13 is still 0. Wait, no - we set r13=0 before vec_loop,
	# and the jump to .Lscalar_start happens before any increment. So r13=0.

.Lscalar_loop:
	cmpq	%r10, %r13
	je	.Lscalar_done

	# Load x[j]
	lea	(%r8, %r13, 8), %r14
	vmovsd	(%r14), %xmm4		# xmm4 = x[j]

	# A[i][j] * x[j]
	lea	(%rbx, %r13, 8), %r15
	vmovsd	(%r15), %xmm5		# xmm5 = A[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = A[i][j] * x[j]
	vaddpd	%xmm5, %xmm2, %xmm2	# xmm2 += A[i][j] * x[j]

	# B[i][j] * x[j]
	lea	(%r12, %r13, 8), %r15
	vmovsd	(%r15), %xmm5		# xmm5 = B[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# xmm5 = B[i][j] * x[j]
	vaddpd	%xmm5, %xmm3, %xmm3	# xmm3 += B[i][j] * x[j]

	addq	$1, %r13
	jmp	.Lscalar_loop

.Lscalar_done:
	# Store tmp[i] = A sum
	lea	(%rcx, %r11, 8), %r14
	vmovsd	%xmm2, (%r14)

	# y[i] = alpha * A_sum + beta * B_sum
	vmulsd	%xmm0, %xmm2, %xmm5	# xmm5 = alpha * A_sum
	vmulsd	%xmm1, %xmm3, %xmm3	# xmm3 = beta * B_sum
	vaddsd	%xmm3, %xmm5, %xmm5	# xmm5 = alpha*A_sum + beta*B_sum

	lea	(%r9, %r11, 8), %r14
	vmovsd	%xmm5, (%r14)

	# Advance row pointers by 8 * n
	movq	%r10, %r15
	imulq	$8, %r15
	addq	%r15, %rbx
	addq	%r15, %r12

	addq	$1, %r11
	jmp	row_loop

.end_outer:
	vzeroupper
	ret

	.size gesummv, .-gesummv
