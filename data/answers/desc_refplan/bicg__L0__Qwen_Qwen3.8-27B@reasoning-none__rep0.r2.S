	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V):
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# r is the 7th argument, on the stack at 8(%rsp)

	# Save callee-saved registers we might use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Load r from stack
	movq	8(%rsp), %r14   # r14 = r pointer

	# Save arguments to callee-saved registers
	movq	%rdi, %r12      # r12 = m
	movq	%rsi, %r13      # r13 = n
	movq	%rcx, %rbx      # rbx = s base
	# rdx = A, r8 = q, r9 = p remain in their original registers

	# We need to compute m*8 for row advancement
	# Store m and n for later use
	movq	%r12, %rcx      # rcx = m (for clearing)

	# Step 1: Clear s[0..m-1] = 0.0
	# Use vector zeroing for the main part, scalar for the tail
	movq	%rbx, %rax      # rax = s pointer
	movq	%r12, %rcx      # rcx = m (number of elements)

	# Calculate how many 4-element groups we can process
	shrq	%rcx, 2
	jz	.Lclear_scalar_start

.Lclear_vec_loop:
	vmovaps	.LLC_zero(%rip), %ymm0
	vmovups	%ymm0, (%rax)
	addq	$32, %rax
	dec	%rcx
	jnz	.Lclear_vec_loop

.Lclear_scalar_start:
	# Handle remaining elements (m mod 4)
	movq	%r12, %rcx
	andq	$3, %rcx
	jz	.Lclear_done

.Lclear_scalar_loop:
	vmovsd	.LLC_zero(%rip), (%rax)
	addq	$8, %rax
	dec	%rcx
	jnz	.Lclear_scalar_loop

.Lclear_done:
	# Step 2: Main loop over rows i = 0 to n-1
	movq	%r13, %rcx      # rcx = n (remaining rows)
	jz	.Lfinish

	# rdx = A base, r8 = q base, r9 = p base
	# r14 = r base

.Lrow_loop:
	# For each row i:
	#   q[i] = 0.0 (but we accumulate into it)
	#   for j = 0 to m-1:
	#     s[j] += r[i] * A[i*m + j]
	#     q[i] += A[i*m + j] * p[j]

	# We'll process 4 elements at a time using AVX

	# Broadcast r[i] into a YMM register
	vbroadcastsd	(%r14), %ymm3   # ymm3 = r[i]
	addq	$8, %r14               # r++

	# Zero the q accumulator
	vxorps	%ymm2, %ymm2         # ymm2 = 0 (q[i] accumulator)

	# Pointers: rdx = A row start, r9 = p, rbx = s
	# We need to iterate j from 0 to m-1 in steps of 4
	movq	%r12, %rax             # rax = m (for loop count)
	movq	%rax, %rcx             # rcx = m
	andq	$-4, %rcx              # rcx = m & ~3 (largest multiple of 4 <= m)
	jz	.Lrow_scalar_only

	# Vector loop: process 4 doubles at a time
	movq	%rdx, %r11             # r11 = A current pointer
	movq	%r9, %r10              # r10 = p current pointer
	movq	%rbx, %r15             # r15 = s current pointer

.Lrow_vec_loop:
	# Load A[i][j..j+3]
	vmovups	(%r11), %ymm0       # ymm0 = A row segment
	# Load p[j..j+3]
	vmovups	(%r10), %ymm1       # ymm1 = p segment

	# ymm2 += A * p  (for q[i] accumulation)
	vmulpd	%ymm0, %ymm1        # ymm1 = A * p
	vaddpd	%ymm1, %ymm2        # ymm2 += A * p

	# s[j..j+3] += r[i] * A[i][j..j+3]
	# ymm3 has r[i] broadcast
	vmulpd	%ymm3, %ymm0        # ymm0 = r[i] * A
	vmovups	(%r15), %ymm1       # ymm1 = s current segment
	vaddpd	%ymm0, %ymm1        # ymm1 = s + r[i]*A
	vmovups	%ymm1, (%r15)      # store back to s

	# Advance pointers
	addq	$32, %r11             # A += 4 elements
	addq	$32, %r10             # p += 4 elements
	addq	$32, %r15             # s += 4 elements

	subq	$4, %rcx
	jnz	.Lrow_vec_loop

	# Scalar tail: handle remaining (m mod 4) elements
	movq	%r12, %rcx
	andq	$3, %rcx
	jz	.Lrow_vec_done

.Lrow_scalar_loop:
	# Load A[i][j]
	vmovsd	(%r11), %xmm0
	# Load p[j]
	vmovsd	(%r10), %xmm1

	# q[i] += A * p
	vmulpd	%xmm0, %xmm1        # xmm1 = A * p
	vaddsd	%xmm1, %xmm2        # xmm2 += A * p  (xmm2 is lower part of ymm2)

	# s[j] += r[i] * A
	vmulpd	%xmm3, %xmm0        # xmm0 = r[i] * A (xmm3 is lower part of ymm3)
	vmovsd	(%r15), %xmm1       # xmm1 = s[j]
	vaddsd	%xmm0, %xmm1        # xmm1 = s[j] + r[i]*A
	vmovsd	%xmm1, (%r15)      # store back

	addq	$8, %r11
	addq	$8, %r10
	addq	$8, %r15
	dec	%rcx
	jnz	.Lrow_scalar_loop

.Lrow_vec_done:
	# Store q[i]
	vmovsd	%xmm2, (%r8)
	addq	$8, %r8               # q++

	# Advance A to next row: A += m * 8 bytes
	leaq	(,%r12,8), %rax       # rax = m * 8
	addq	%rax, %rdx             # A += m*8

	# Decrement row count
	dec	%rcx
	jnz	.Lrow_loop

.Lfinish:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.data
	.align 32
.LLC_zero:
	.zero	32

	.size bicg, .-bicg
