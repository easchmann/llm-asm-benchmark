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
#   Part 1: For each row i, compute dot product of A[i][*] with y_1, add to x1[i]
#   Part 2: For each row j, for each col i, x2[i] += A[j][i] * y_2[j]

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

	mov	%r12, %r10      # r10 = n (for outer loop counter)
	mov	$0, %r9         # r9 = i (row index)

.Lrow_loop:
	cmp	%r10, %r9
	je	.Lrow_done

	# Compute dot product for row i
	mov	%r12, %rax
	imul	%r9, %rax        # rax = i * n (offset into A)
	add	%r11, %rax        # rax = &A[i*n] (pointer to start of row i)
	mov	%rax, %rdi        # rdi = pointer to A row i

	mov	%r15, %rsi        # rsi = y_1 pointer

	# We'll use AVX2 for vectorized dot product with 4 doubles per vector.
	# Use ymm0 as accumulator.

	vxorps	%ymm0, %ymm0, %ymm0

	# Count how many full groups of 4 we can do
	mov	%r12, %r10
	shr	$2, %r10        # r10 = n / 4

	jz	.Lrow_remainder

.Lrow_vec_loop:
	# Load 4 doubles from A row and 4 from y_1
	vmovupd	(%rdi), %ymm1
	vmovupd	(%rsi), %ymm2
	add	$32, %rdi
	add	$32, %rsi

	# Multiply and accumulate using FMA
	vfmadd231pd	%ymm1, %ymm2, %ymm0

	dec	%r10
	jnz	.Lrow_vec_loop

	# Now we have the sum of products in %ymm0 (4 lanes)
	# Reduce: sum all 4 doubles in ymm0 to a single scalar

	# Move high 128 bits to another register and add
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# Now xmm0 has 2 doubles: [sum_lo, sum_hi]
	# We need to add these two
	# Use horizontal add: extract high double and add
	vextractf128	$0, %ymm0, %xmm2   # This gives low 128 bits (same as xmm0)
	# Actually, let's do it differently:
	# After first add, xmm0 = [a+b, c+d] where a,b are low pair, c,d are high pair
	# We want (a+b) + (c+d)
	# Move high 64 bits of xmm0 to xmm1
	movhlps	%xmm0, %xmm1   # xmm1 = [c+d, a+b] (actually movhlps gets high 64 bits to low)
	# Actually movhlps: xmm1 gets high 64 bits of xmm0 in its low 64 bits
	# So xmm1[0..63] = xmm0[64..127] = c+d
	# xmm1[64..127] = unchanged
	addsd	%xmm1, %xmm0
	# Now xmm0 low 64 bits = (a+b) + (c+d)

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
	movsd	%xmm0, %xmm1
	addsd	(%rax), %xmm1
	movsd	%xmm1, (%rax)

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
	mov	%r14, %rsi        # rsi = x2 pointer

.Lcol_vec_loop:
	# Process 4 at a time using AVX2
	mov	%r10, %rax
	shr	$2, %rax
	jz	.Lcol_remainder

.Lcol_vloop:
	# Load 4 doubles from A row
	vmovupd	(%rdi), %ymm1
	# Multiply by scalar y_2[j] in xmm0
	# We need to broadcast xmm0 to ymm0
	vpbroadcastq	%xmm0, %ymm0
	vmulpd	%ymm1, %ymm0, %ymm1
	# Load 4 doubles from x2
	vmovupd	(%rsi), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	# Store back to x2
	vmovupd	%ymm2, (%rsi)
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
