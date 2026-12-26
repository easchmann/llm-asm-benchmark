	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

jacobi2d:
	# Arguments:
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A (double*)
	#   %rcx = B (double*)
	#
	# System V: caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-15
	# System V: callee-saved: rbx, rbp, r12, r13, r14, r15

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments in callee-saved registers
	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# Load constant 0.2 into xmm0
	# 0.2 in double: 0x3FC999999999999A
	movsd	.LLC0, %xmm0

	# Main loop over tsteps
	# t = 0 to tsteps-1
	movq	$0, %rax		# t counter

.LL_t_loop:
	cmpq	%r12, %rax
	je	.LL_done

	# --- First half: compute B from A ---
	# for i = 1 to n-2
	movq	$1, %rbx		# i
	cmpq	%r13, %rbx
	je	.LL_second_half	# if i == n, skip (but i < n-1 so i goes up to n-2)

.LL_i_loop_B:
	cmpq	%r13, %rbx
	je	.LL_second_half	# if i == n-1, we've done i=1..n-2

	# for j = 1 to n-2
	movq	$1, %rcx		# j

.LL_j_loop_B:
	# check j < n-1
	movq	%r13, %rax
	decq	%rax			# n-1
	cmpq	%rax, %rcx
	je	.LL_next_i_B		# if j == n-1, done

	# Compute: A[i*n+j] = A + i*n + j
	# A_ptr = r14 + i*n + j
	movq	%r13, %rax
	imulq	%rbx, %rax		# a = i * n
	addq	%rcx, %rax		# a = i*n + j
	addq	%r14, %rax		# rax = A + i*n + j

	# Load the 5 values:
	# A[i*n + j]      -> rax
	# A[i*n + j - 1]  -> rax - 8
	# A[i*n + j + 1]  -> rax + 8
	# A[(i+1)*n + j]  -> rax + n*8
	# A[(i-1)*n + j]  -> rax - n*8

	movsd	(%rax), %xmm1		# A[i*n+j]
	movsd	-8(%rax), %xmm2		# A[i*n+j-1]
	movsd	8(%rax), %xmm3		# A[i*n+j+1]

	# n*8 bytes offset
	movq	%r13, %r8
	shlq	$3, %r8			# r8 = n * 8

	movsd	%r8(%rax), %xmm4	# A[(i+1)*n+j]
	movsd	-%r8(%rax), %xmm5	# A[(i-1)*n+j]

	# Sum: 0.2 * (v0 + v1 + v2 + v3 + v4)
	# Add them all up
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to B[i*n + j]
	# B_ptr = r15 + i*n + j
	# We have i*n in %r9? No, we computed it. Let's recompute or save it.
	# Actually, we can compute B offset similarly.
	movq	%r13, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	addq	%r15, %rax
	movsd	%xmm1, (%rax)

	# Increment j
	incq	%rcx
	jmp	.LL_j_loop_B

.LL_next_i_B:
	# Increment i
	incq	%rbx
	jmp	.LL_i_loop_B

	# --- Second half: compute A from B ---
.LL_second_half:
	movq	$1, %rbx		# i

.LL_i_loop_A:
	cmpq	%r13, %rbx
	je	.LL_next_t

.LL_j_loop_A:
	movq	%r13, %rax
	decq	%rax			# n-1
	cmpq	%rax, %rcx
	je	.LL_next_i_A

	# B[i*n + j]
	movq	%r13, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	addq	%r15, %rax		# rax = B + i*n + j

	movsd	(%rax), %xmm1		# B[i*n+j]
	movsd	-8(%rax), %xmm2		# B[i*n+j-1]
	movsd	8(%rax), %xmm3		# B[i*n+j+1]

	movq	%r13, %r8
	shlq	$3, %r8			# n*8

	movsd	%r8(%rax), %xmm4	# B[(i+1)*n+j]
	movsd	-%r8(%rax), %xmm5	# B[(i-1)*n+j]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	mulsd	%xmm0, %xmm1

	# Store to A[i*n + j]
	movq	%r13, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	addq	%r14, %rax
	movsd	%xmm1, (%rax)

	incq	%rcx
	jmp	.LL_j_loop_A

.LL_next_i_A:
	incq	%rbx
	jmp	.LL_i_loop_A

.LL_next_t:
	incq	%rax
	jmp	.LL_t_loop

.LL_done:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.LLC0:
	.long	0x9999999a
	.long	0x3fc9
	.previous

	.size	jacobi2d, .-jacobi2d
