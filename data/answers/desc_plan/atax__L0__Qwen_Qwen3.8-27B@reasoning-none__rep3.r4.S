	.text
	.globl atax
	.p2align 4
	.type atax, @function

atax:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Argument mapping (System V AMD64 ABI):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = x
	# %r8  = y
	# %r9  = tmp

	# Save arguments to stable registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,	%rbx		# rbx = y
	movq	%r9,	%r10		# r10 = tmp

	# ------------------------------------------------------------------
	# Step 1: Initialize y[0..n-1] to 0.0
	# ------------------------------------------------------------------
	leaq	(%rbx), %rax		# rax = current pointer to y
	movq	%r13, %rcx		# rcx = n (remaining elements to zero)

	# Create zero vector
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector zero loop (4 doubles at a time)
	cmpq	$4, %rcx
	jl	.Lzero_y_scalar_start

.Lzero_y_vec:
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lzero_y_vec

.Lzero_y_scalar_start:
	# Scalar zero for remaining elements
	cmpq	$0, %rcx
	je	.Lzero_y_done
.Lzero_y_scalar:
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Lzero_y_scalar
.Lzero_y_done:

	# ------------------------------------------------------------------
	# Step 2: Outer loop over rows i = 0..m-1
	# ------------------------------------------------------------------
	xorq	%rdi, %rdi		# rdi = i = 0
	cmpq	$0, %r12
	je	.Lepilogue		# m == 0 (should not happen per spec, but safe)

.Louter_loop:
	# Compute base address of row i: A + i * n * 8
	# rdi = i, r13 = n
	movq	%rdi, %rdx		# temp copy for multiplication
	imulq	%r13, %rdx		# rdx = i * n (element offset)
	leaq	(%r14, %rdx, 8), %rax	# rax = pointer to A[i*n] (start of row)
	leaq	(%r10, %rdx, 8), %r8	# r8 = pointer to tmp[i]

	# ------------------------------------------------------------------
	# Inner Loop 1: Compute dot product tmp[i] = sum(A[i][j] * x[j])
	# ------------------------------------------------------------------
	vpxor	%ymm0, %ymm0, %ymm0		# ymm0 = accumulator (zero)
	movq	%r15, %rcx			# rcx = pointer to x
	movq	%r13, %r11			# r11 = n (loop counter)

	# Vector dot product loop
	cmpq	$4, %r11
	jl	.Ldot_scalar_start

.Ldot_vec:
	vmovupd	(%rax), %ymm1		# load A[i][j..j+3]
	vmovupd	(%rcx), %ymm2		# load x[j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %r11
	cmpq	$4, %r11
	jge	.Ldot_vec

.Ldot_scalar_start:
	# Scalar dot product for remaining elements
	cmpq	$0, %r11
	je	.Ldot_done
.Ldot_scalar:
	vmovsd	(%rax), %xmm1
	vmovsd	(%rcx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rax
	addq	$8, %rcx
	decq	%r11
	jne	.Ldot_scalar
.Ldot_done:

	# Horizontal sum of ymm0: sum all 4 lanes into xmm0
	vhaddpd	%ymm0, %ymm0, %ymm0
	vpermilpd	$5, %xmm0, %xmm1	# lane0 = lane0+lane1, lane1 = lane2+lane3
	vaddpd	%xmm0, %xmm1, %xmm0	# lane0 = sum of all 4

	# Store scalar result to tmp[i]
	movsd	%xmm0, (%r8)

	# ------------------------------------------------------------------
	# Inner Loop 2: Update y[j] += A[i][j] * tmp[i]
	# ------------------------------------------------------------------
	# Load scalar tmp[i] and broadcast to YMM
	vmovsd	(%r8), %xmm0
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]

	# Reset pointers
	# Recompute: rax = A + i*n
	movq	%rdi, %rdx
	imulq	%r13, %rdx
	leaq	(%r14, %rdx, 8), %rax		# rax = pointer to A[i*n]

	# Reset counter and y pointer
	movq	%r13, %r11			# r11 = n
	movq	%rbx, %rcx			# rcx = pointer to y

	# Vector update loop
	cmpq	$4, %r11
	jl	.Lupdate_y_scalar_start

.Lupdate_y_vec:
	vmovupd	(%rax), %ymm2		# load A[i][j..j+3]
	vmulpd	%ymm1, %ymm2, %ymm2		# A * tmp[i]
	vmovupd	(%rcx), %ymm3		# load y[j..j+3]
	vaddpd	%ymm2, %ymm3, %ymm3		# y += A*tmp[i]
	vmovupd	%ymm3, (%rcx)		# store y
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %r11
	cmpq	$4, %r11
	jge	.Lupdate_y_vec

.Lupdate_y_scalar_start:
	# Scalar update for remaining elements
	cmpq	$0, %r11
	je	.Lupdate_y_done
.Lupdate_y_scalar:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2		# A * tmp[i] (xmm1 has broadcasted scalar)
	vmovsd	(%rcx), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	movsd	%xmm3, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%r11
	jne	.Lupdate_y_scalar
.Lupdate_y_done:

	# Advance outer loop
	incq	%rdi
	cmpq	%r12, %rdi
	jl	.Louter_loop

.Lepilogue:
	vzeroupper
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
