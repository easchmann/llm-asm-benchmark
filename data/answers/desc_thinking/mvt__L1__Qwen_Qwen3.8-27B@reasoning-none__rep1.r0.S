	.text
	.globl mvt
	.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V calling convention for x86-64 Linux:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# Computes:
#   for each row i: x1[i] += sum_j A[i][j] * y_1[j]
#   for each col i: x2[i] += sum_j A[j][i] * y_2[j]
#
# Strategy:
#   We'll process the matrix in chunks. For each row i, we compute the dot product
#   of A[i][0..n-1] with y_1[0..n-1] and add to x1[i].
#   For x2, we need: for each column i, sum over j of A[j][i] * y_2[j].
#   This is equivalent to: for each row j, for each column i, x2[i] += A[j][i] * y_2[j].
#
# We'll handle x1 in one pass (row-wise), and x2 in another pass (also row-wise,
# but updating x2 elements).
#
# Let's use vectorized dot products where possible.

mvt:
	push	%rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%rbx

	mov	%rdi, %r12      # r12 = n
	mov	%rsi, %r13      # r13 = x1
	mov	%rdx, %r14      # r14 = x2
	mov	%rcx, %r15      # r15 = y_1
	mov	%r8,  %rbx      # rbx  = y_2
	mov	%r9,  %r11      # r11  = A

	# Handle n == 0 (though problem says n >= 1, but let's be safe)
	cmp	$0, %r12
	je	.Ldone

	# -------------------------------------------------------
	# Part 1: Compute x1[i] += sum_j A[i][j] * y_1[j] for i = 0..n-1
	# -------------------------------------------------------
	# For each row i:
	#   dot = 0
	#   for j = 0..n-1:
	#     dot += A[i*n + j] * y_1[j]
	#   x1[i] += dot
	#
	# We'll use AVX2 for vectorized dot product with 4 doubles per vector.

	mov	%r12, %r10      # r10 = n (for loop counter)
	mov	$0, %r9         # r9 = i (row index)

.Lrow_loop:
	cmp	%r10, %r9
	je	.Lrow_done

	# Compute dot product for row i
	mov	%r12, %rax
	imul	%r9, %rax        # rax = i * n (offset into A)
	add	%r11, %rax        # rax = &A[i*n] (pointer to start of row i)
	mov	%rax, %r8         # r8 = pointer to A row i

	mov	%r15, %rax        # rax = y_1
	# r8 = A row pointer, rax = y_1 pointer

	# We'll accumulate using 4 XMM registers (or YMM for 4 doubles each with AVX2)
	# Let's use AVX2: each YMM holds 4 doubles.
	# We need 4 accumulators to handle the 4 lanes properly.
	
	# Load 4 accumulators as zero
	vxorps	%zmm0, %zmm0, %zmm0
	vxorps	%zmm1, %zmm1, %zmm1
	vxorps	%zmm2, %zmm2, %zmm2
	vxorps	%zmm3, %zmm3, %zmm3

	# We need to process n elements. Use a loop with unrolling by 4.
	mov	%r12, %r10        # r10 = n (count)
	mov	%r8, %rdi         # rdi = A row pointer
	mov	%rax, %rsi        # rsi = y_1 pointer

	# Count how many full groups of 4 we can do
	shr	%r10, 2
	jz	.Lrow_remainder

.Lrow_vec_loop:
	# Load 4 doubles from A row and 4 from y_1
	vmovup	(%rdi), %zmm0
	vmovup	(%rsi), %zmm1
	add	$32, %rdi
	add	$32, %rsi

	# Multiply and accumulate
	vfmadd231pd	%zmm0, %zmm1, %zmm2
	vsub	%r10, 1, %r10
	jnz	.Lrow_vec_loop

	# Now we have the sum of products in %zmm2 (4 lanes)
	# But wait, we need to sum across all 4 lanes.
	# Actually, we need to reduce the 4 values in zmm2 to a single scalar.
	
	# Reduce zmm2: sum all 4 doubles
	# Move high 128 bits to another register and add
	vextractf128	$1, %zmm2, %zmm3
	vaddpd	%zmm2, %zmm3, %zmm2
	# Now zmm2 has 2 doubles: [sum_lo, sum_hi]
	# Extract the second double
	vextractf128	$1, %zmm2, %zmm3
	# Hmm, let me think again. zmm2 after add has [a+b, c+d, e+f, g+h] where originally we had 4 separate products... 
	# Wait, I made an error. Let me reconsider.
	
	# Actually, in the loop, I'm overwriting zmm0 and zmm1 each iteration, and accumulating into zmm2.
	# After the loop, zmm2 contains 4 partial sums (one per lane). I need to sum all 4.
	
	# Let me redo the reduction properly.
	# zmm2 = [s0, s1, s2, s3]
	# I want s0+s1+s2+s3.
	
	# First, add s0+s1 (lower two) and s2+s3 (upper two)
	# Permute to get [s1, s0, s3, s2]? No, simpler:
	# Use shufpd to swap within pairs.
	
	# Actually, let me use a cleaner approach:
	# Move the upper 128 to a temp, add
	vextractf128	$1, %zmm2, %zmm3
	vaddpd	%zmm2, %zmm3, %zmm2
	# zmm2 now = [s0+s2, s1+s3, ?, ?] -- no wait, that's not right either.
	
	# zmm2 = [s0, s1, s2, s3]
	# zmm3 = [s2, s3, ?, ?] (from extractf128 $1)
	# zmm2 + zmm3 = [s0+s2, s1+s3, ?, ?]
	
	# Now extract the second 128-bit chunk:
	vextractf128	$1, %zmm2, %zmm3
	# zmm3 = [s1+s3, ?, ?, ?]
	# zmm2 lower 128 = [s0+s2, s1+s3, ...]
	# Wait, I need to be more careful. Let me use a different reduction.
	
	# Let me just reload and use scalar or a simpler vector reduction.
	# For simplicity and correctness, let me use a scalar reduction from zmm2.
	
	# Actually, let me just do this: after the vector loop, zmm2 has 4 values.
	# Convert to scalar:
	vmovupd	%zmm2, (%rsp)
	# Now the 4 doubles are on the stack. Sum them.
	movsd	(%rsp), %xmm0
	addsd	8(%rsp), %xmm0
	addsd	16(%rsp), %xmm0
	addsd	24(%rsp), %xmm0
	# xmm0 now has the dot product (lower 64 bits)
	
.Lrow_remainder:
	# Handle remaining elements (n % 4 of them)
	mov	%r12, %rax
	and	$3, %rax
	mov	%rax, %r10        # r10 = n % 4

.Lrow_rem_loop:
	test	%r10, %r10
	jz	.Lrow_add_x1

	# Scalar multiply and add
	movsd	(%rdi), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	add	$8, %rdi
	add	$8, %rsi
	dec	%r10
	jnz	.Lrow_rem_loop

.Lrow_add_x1:
	# Add to x1[i]
	# x1 + i*8
	lea	(%r13, %r9, 8), %rax
	movsd	%rax, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, %rax

	# Next row
	inc	%r9
	jmp	.Lrow_loop

.Lrow_done:
	# -------------------------------------------------------
	# Part 2: Compute x2[i] += sum_j A[j][i] * y_2[j] for i = 0..n-1
	# -------------------------------------------------------
	# For each row j:
	#   for each col i:
	#     x2[i] += A[j][i] * y_2[j]
	#
	# We'll iterate over rows j, and for each row, multiply A[j][0..n-1] by y_2[j]
	# and add to x2[0..n-1].
	#
	# This is a rank-1 update: x2 += A_row * y_2[j]
	# where A_row is the j-th row of A, and y_2[j] is a scalar.

	mov	$0, %r9           # r9 = j (row index)

.Lcol_loop:
	cmp	%r12, %r9
	je	.Lcol_done

	# Load y_2[j]
	movsd	(%rbx, %r9, 8), %xmm0

	# Pointer to A[j*n]
	mov	%r12, %rax
	imul	%r9, %rax
	add	%r11, %rax
	mov	%rax, %rdi         # rdi = &A[j*n]

	# Now add A[j][i] * y_2[j] to x2[i] for i = 0..n-1
	mov	%r12, %r10        # r10 = n (count)
	mov	%r13, %rsi        # rsi = x2 pointer

.Lcol_vec_loop:
	# Process 4 at a time using AVX2
	shr	%r10, 2
	jz	.Lcol_remainder

.Lcol_vloop:
	# Load 4 doubles from A row
	vmovup	(%rdi), %zmm1
	# Multiply by scalar y_2[j] in xmm0
	# We need to broadcast xmm0 to zmm0
	vpbroadcastq	%xmm0, %zmm0
	vmulpd	%zmm1, %zmm0, %zmm1
	# Load 4 doubles from x2
	vmovup	(%rsi), %zmm2
	vaddpd	%zmm1, %zmm2, %zmm2
	# Store back to x2
	vmovup	%zmm2, (%rsi)
	add	$32, %rdi
	add	$32, %rsi
	dec	%r10
	jnz	.Lcol_vloop

.Lcol_remainder:
	# Get n % 4
	mov	%r12, %rax
	and	$3, %rax
	mov	%rax, %r10

.Lcol_rem_loop:
	test	%r10, %r10
	jz	.Lcol_next_row

	movsd	(%rdi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rsi), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rsi)
	add	$8, %rdi
	add	$8, %rsi
	dec	%r10
	jnz	.Lcol_rem_loop

.Lcol_next_row:
	inc	%r9
	jmp	.Lcol_loop

.Lcol_done:
.Ldone:
	pop	%rbx
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	pop	%rbp
	ret
	.size mvt, .-mvt
