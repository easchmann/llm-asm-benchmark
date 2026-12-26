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
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# Save arguments in callee-saved registers
	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# Load constant 0.2 into xmm0
	# 0.2 in double: 0x3FC999999999999A
	movsd	.LLC0(%rip), %xmm0

	# Precompute n*8 (byte offset for one row)
	movq	%r13, %r9
	shlq	$3, %r9		# r9 = n * 8

	# Main loop over tsteps
	# t = 0 to tsteps-1
	movq	$0, %rax		# t counter

.LL_t_loop:
	cmpq	%r12, %rax
	je	.LL_done

	# --- First half: compute B from A ---
	# for i = 1 to n-2
	movq	$1, %rbx		# i
	movq	%r13, %r10
	decq	%r10			# r10 = n - 1

.LL_i_loop_B:
	cmpq	%r10, %rbx
	jge	.LL_second_half	# if i >= n-1, we've done i=1..n-2

	# for j = 1 to n-2
	movq	$1, %rcx		# j

.LL_j_loop_B:
	cmpq	%r10, %rcx
	jge	.LL_next_i_B		# if j >= n-1, done

	# Compute: A[i*n+j]
	# r11 = A + i*n + j
	movq	%rbx, %r11
	imulq	%r13, %r11		# r11 = i * n
	addq	%rcx, %r11		# r11 = i*n + j
	leaq	(, %r11, 8), %r11	# r11 = (i*n + j) * 8
	addq	%r14, %r11		# r11 = A + (i*n + j) * 8

	# Load the 5 values:
	movsd	(%r11), %xmm1		# A[i*n+j]
	movsd	-8(%r11), %xmm2		# A[i*n+j-1]
	movsd	8(%r11), %xmm3		# A[i*n+j+1]
	movsd	%r9(%r11), %xmm4		# A[(i+1)*n+j]

	# A[(i-1)*n + j] = A[i*n+j] - n*8
	movq	%r11, %r10
	subq	%r9, %r10		# r10 = A + (i-1)*n + j
	movsd	(%r10), %xmm5		# A[(i-1)*n+j]

	# Sum: 0.2 * (v0 + v1 + v2 + v3 + v4)
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to B[i*n + j]
	# B_ptr = r15 + (i*n + j) * 8
	movq	%rbx, %r10
	imulq	%r13, %r10		# r10 = i * n
	addq	%rcx, %r10		# r10 = i*n + j
	leaq	(, %r10, 8), %r10	# r10 = (i*n + j) * 8
	addq	%r15, %r10		# r10 = B + (i*n + j) * 8
	movsd	%xmm1, (%r10)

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
	cmpq	%r10, %rbx
	jge	.LL_next_t

	# for j = 1 to n-2
	movq	$1, %rcx		# j

.LL_j_loop_A:
	cmpq	%r10, %rcx
	jge	.LL_next_i_A

	# B[i*n + j]
	# r11 = B + (i*n + j) * 8
	movq	%rbx, %r11
	imulq	%r13, %r11		# r11 = i * n
	addq	%rcx, %r11		# r11 = i*n + j
	leaq	(, %r11, 8), %r11	# r11 = (i*n + j) * 8
	addq	%r15, %r11		# r11 = B + (i*n + j) * 8

	movsd	(%r11), %xmm1		# B[i*n+j]
	movsd	-8(%r11), %xmm2		# B[i*n+j-1]
	movsd	8(%r11), %xmm3		# B[i*n+j+1]
	movsd	%r9(%r11), %xmm4		# B[(i+1)*n+j]

	# B[(i-1)*n + j]
	movq	%r11, %r10
	subq	%r9, %r10		# r10 = B + (i-1)*n + j
	movsd	(%r10), %xmm5		# B[(i-1)*n+j]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	mulsd	%xmm0, %xmm1

	# Store to A[i*n + j]
	movq	%rbx, %r10
	imulq	%r13, %r10		# r10 = i * n
	addq	%rcx, %r10		# r10 = i*n + j
	leaq	(, %r10, 8), %r10	# r10 = (i*n + j) * 8
	addq	%r14, %r10		# r10 = A + (i*n + j) * 8
	movsd	%xmm1, (%r10)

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
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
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
