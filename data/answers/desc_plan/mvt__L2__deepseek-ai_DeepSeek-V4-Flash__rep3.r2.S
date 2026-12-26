	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Copy arguments to callee-saved registers
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# x1
	movq	%rdx, %r14		# x2
	movq	%rcx, %rbp		# y_1
	movq	%r8,  %r15		# y_2
	movq	%r9,  %rbx		# A

	# -----------------------------------------------------------------
	# Product 1: x1 += A * y_1
	# -----------------------------------------------------------------
	movq	%r12, %rax
	testq	%rax, %rax
	jle	.product2_start

	movq	%rbx, %r9		# A pointer for product 1
	xorq	%rdi, %rdi		# i = 0 (outer loop counter)

.row_loop:
	# Compute row sum for row i
	xorpd	%xmm0, %xmm0		# scalar accumulator
	vxorpd	%ymm1, %ymm1, %ymm1	# vector accumulator (4 doubles)

	# Row pointer = A + i*n*8
	movq	%r12, %rcx
	imulq	%rdi, %rcx		# i*n
	leaq	(%r9,%rcx,8), %rsi	# row_ptr = A + i*n*8

	# y_ptr = y_1
	movq	%rbp, %rdx

	# k = 0 (inner loop counter)
	xorq	%r8, %r8

	# Vector loop (4 doubles at a time)
	cmpq	$4, %r12
	jl	.vector_done

	movq	%r12, %r10
	subq	$3, %r10		# loop while k <= n-4
.vector_loop:
	cmpq	%r10, %r8
	jg	.vector_done
	vmovupd	(%rsi,%r8,8), %ymm2
	vmovupd	(%rdx,%r8,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %r8
	jmp	.vector_loop

.vector_done:
	# Horizontal sum of ymm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm0

	# SSE2 phase (2 doubles)
	movq	%r12, %r10
	subq	%r8, %r10		# remaining
	cmpq	$2, %r10
	jl	.sse_done
	xorpd	%xmm1, %xmm1
	vmovupd	(%rsi,%r8,8), %xmm2
	vmovupd	(%rdx,%r8,8), %xmm3
	vmulpd	%xmm3, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$2, %r8

.sse_done:
	# Scalar phase
	movq	%r12, %r10
	subq	%r8, %r10		# remaining
	testq	%r10, %r10
	jz	.row_done
	vmovsd	(%rsi,%r8,8), %xmm1
	vmovsd	(%rdx,%r8,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.row_done:
	# x1[i] += sum
	movq	%rdi, %rcx
	leaq	(%r13,%rcx,8), %rax	# &x1[i]
	vmovsd	(%rax), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)

	incq	%rdi
	cmpq	%r12, %rdi
	jl	.row_loop

.product2_start:
	# -----------------------------------------------------------------
	# Product 2: x2 += A^T * y_2
	# -----------------------------------------------------------------
	movq	%r12, %rax
	testq	%rax, %rax
	jle	.finish

	movq	%rbx, %r9		# A pointer
	xorq	%rdi, %rdi		# j = 0 (outer loop)

.col_loop:
	# Compute column sum for column j
	xorpd	%xmm0, %xmm0		# scalar accumulator
	vxorpd	%ymm1, %ymm1, %ymm1	# vector accumulator

	# i = 0
	xorq	%r8, %r8

	# Vector loop over rows (4 at a time)
	cmpq	$4, %r12
	jl	.col_vector_done

	movq	%r12, %r10
	subq	$3, %r10		# loop while i <= n-4
.col_vector_loop:
	cmpq	%r10, %r8
	jg	.col_vector_done

	# Load 4 elements from column j: A[i*n+j], A[(i+1)*n+j], A[(i+2)*n+j], A[(i+3)*n+j]
	# Column index j is fixed; row index is i, i+1, i+2, i+3
	# Address = A + (row*n + j)*8

	# Build vector ymm2 = [A[i*n+j], A[(i+1)*n+j], A[(i+2)*n+j], A[(i+3)*n+j]]
	# We'll load them individually and combine

	# Element 0: row i
	movq	%r8, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm2	# xmm2 = [A[i*n+j], 0]

	# Element 1: row i+1
	movq	%r8, %r11
	addq	$1, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm3	# xmm3 = [A[(i+1)*n+j], 0]

	# Element 2: row i+2
	movq	%r8, %r11
	addq	$2, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm4	# xmm4 = [A[(i+2)*n+j], 0]

	# Element 3: row i+3
	movq	%r8, %r11
	addq	$3, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm5	# xmm5 = [A[(i+3)*n+j], 0]

	# Combine into ymm2: [elem0, elem1, elem2, elem3]
	# First combine pairs: [elem0, elem1] and [elem2, elem3]
	vunpcklpd	%xmm3, %xmm2, %xmm6	# xmm6 = [elem1, elem0]
	vunpcklpd	%xmm5, %xmm4, %xmm7	# xmm7 = [elem3, elem2]

	# Now ymm6 = [elem1, elem0, 0, 0], ymm7 = [elem3, elem2, 0, 0]
	vinsertf128	$1, %xmm7, %ymm6, %ymm2	# ymm2 = [elem3, elem2, elem1, elem0]

	# Reorder to [elem0, elem1, elem2, elem3]
	vpermpd	$0x1B, %ymm2, %ymm2	# reverse: [elem0, elem1, elem2, elem3]

	# Load 4 elements from y_2 (contiguous)
	vmovupd	(%r15,%r8,8), %ymm3

	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	$4, %r8
	jmp	.col_vector_loop

.col_vector_done:
	# Accumulate vector sum into scalar
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm0

	# SSE2 phase (2 doubles)
	movq	%r12, %r10
	subq	%r8, %r10		# remaining
	cmpq	$2, %r10
	jl	.col_sse_done

	# Load 2 elements from column: rows i and i+1
	movq	%r8, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm2	# element i

	movq	%r8, %r11
	addq	$1, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm3	# element i+1

	# Combine into xmm2 = [elem1, elem0]
	vunpcklpd	%xmm3, %xmm2, %xmm2	# xmm2 = [elem1, elem0]

	# Load 2 from y_2 (contiguous)
	vmovupd	(%r15,%r8,8), %xmm3

	vmulpd	%xmm3, %xmm2, %xmm2
	xorpd	%xmm1, %xmm1
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$2, %r8

.col_sse_done:
	# Scalar phase
	movq	%r12, %r10
	subq	%r8, %r10		# remaining
	testq	%r10, %r10
	jz	.col_done

	movq	%r8, %r11
	imulq	%r12, %r11
	leaq	(%r9,%r11,8), %rcx
	vmovsd	(%rcx,%rdi,8), %xmm1
	vmovsd	(%r15,%r8,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.col_done:
	# x2[j] += sum
	movq	%rdi, %rax
	leaq	(%r14,%rax,8), %rcx
	vmovsd	(%rcx), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)

	incq	%rdi
	cmpq	%r12, %rdi
	jl	.col_loop

.finish:
	# Restore callee-saved registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
.size mvt, .-mvt
