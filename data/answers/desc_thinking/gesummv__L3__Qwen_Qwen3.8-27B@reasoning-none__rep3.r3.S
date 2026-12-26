	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = B
	# r8 = tmp
	# r9 = x
	# [rsp+8] = y
	#
	# y = alpha * (A * x) + beta * (B * x)
	#
	# A and B are n x n matrices stored row-major.
	# x is a vector of length n.
	# tmp is scratch space of length n.
	# y is the output vector of length n.

	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# After 8 pushes, y is at [rsp+64]
	movq 64(%rsp), %r10    # r10 = y
	movq %rdi, %r11        # r11 = n

	xorq %r14, %r14        # r14 = i (row index)

	# First pass: compute tmp[i] = alpha * (A[i] · x)
.LA_ax_loop:
	cmpq %r11, %r14
	je .LA_ax_done

	# Compute dot product of A's row r14 with x
	movq %r11, %r15        # r15 = n (inner loop count)
	xorq %r12, %r12        # r12 = j (column index)
	pxor %xmm3, %xmm3     # accumulator = 0

	# Pointer to start of row r14 in A: A + r14 * n * 8
	movq %r14, %r13
	imulq %r11, %r13
	shlq $3, %r13
	leaq (%rdx, %r13), %r13  # r13 points to A[r14][0]

	# x pointer
	leaq (%r9), %rax       # rax points to x[0]

.LA_ax_inner:
	# Load A[r14][j]
	movsd (%r13), %xmm4

	# Load x[j]
	movsd (%rax), %xmm5

	# Multiply and accumulate
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3

	# Advance
	addq $8, %r13
	addq $8, %rax
	incq %r12
	cmpq %r15, %r12
	jne .LA_ax_inner

	# tmp[r14] = alpha * accumulator
	mulsd %xmm0, %xmm3     # multiply by alpha

	# Store tmp[r14]
	movq %r14, %rax
	shlq $3, %rax
	movsd %xmm3, (%r8, %rax)

	incq %r14
	jmp .LA_ax_loop

.LA_ax_done:
	# Second pass: compute y[i] = beta * (B[i] · x) + tmp[i]
	xorq %r14, %r14

.LA_bx_loop:
	cmpq %r11, %r14
	je .LA_bx_done

	# Compute dot product of B's row r14 with x
	movq %r11, %r15        # r15 = n (inner loop count)
	xorq %r12, %r12        # r12 = j (column index)
	pxor %xmm3, %xmm3     # accumulator = 0

	# Pointer to start of row r14 in B: B + r14 * n * 8
	movq %r14, %r13
	imulq %r11, %r13
	shlq $3, %r13
	leaq (%rcx, %r13), %r13  # r13 points to B[r14][0]

	# x pointer
	leaq (%r9), %rax       # rax points to x[0]

.LA_bx_inner:
	# Load B[r14][j]
	movsd (%r13), %xmm4

	# Load x[j]
	movsd (%rax), %xmm5

	# Multiply and accumulate
	mulsd %xmm5, %xmm4
	addsd %xmm4, %xmm3

	# Advance
	addq $8, %r13
	addq $8, %rax
	incq %r12
	cmpq %r15, %r12
	jne .LA_bx_inner

	# y[r14] = beta * accumulator + tmp[r14]
	mulsd %xmm1, %xmm3     # multiply by beta

	# Load tmp[r14]
	movq %r14, %rax
	shlq $3, %rax
	movsd (%r8, %rax), %xmm6

	# Add
	addsd %xmm6, %xmm3

	# Store y[r14]
	movsd %xmm3, (%r10, %rax)

	incq %r14
	jmp .LA_bx_loop

.LA_bx_done:
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size gesummv, .-gesummv
