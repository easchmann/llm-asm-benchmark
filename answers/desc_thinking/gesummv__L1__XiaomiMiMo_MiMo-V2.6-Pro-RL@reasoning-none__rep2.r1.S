	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Prologue: Save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Arguments (System V AMD64 ABI):
	# n: %rdi
	# alpha: %xmm0
	# beta: %xmm1
	# A: %rsi
	# B: %rdx
	# tmp: %rcx
	# x: %r8
	# y: %r9

	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r12		# r12 = A pointer
	movq	%rdx, %r13		# r13 = B pointer
	movq	%rcx, %r14		# r14 = tmp pointer
	movq	%r8, %rbx		# rbx = x pointer
	movq	%r9, %rax		# rax = y pointer

	# Broadcast alpha and beta to vector registers for the final calculation
	vbroadcastsd %xmm0, %ymm10	# ymm10 = alpha (broadcast to 4 doubles)
	vbroadcastsd %xmm1, %ymm11	# ymm11 = beta (broadcast to 4 doubles)

	xorl	%r8d, %r8d		# r8 = i = 0

.L_outer:
	cmpq	%r15, %r8
	jge	.L_done

	# Calculate row pointers for A[i] and B[i]
	movq	%r8, %rdi
	imulq	%r15, %rdi		# rdi = i * n
	leaq	(%r12,%rdi,8), %rsi	# rsi = &A[i][0]
	leaq	(%r13,%rdi,8), %rdi	# rdi = &B[i][0]

	# Initialize accumulators
	vpxor	%ymm4, %ymm4, %ymm4	# Vector accumulator for A*x
	vpxor	%ymm5, %ymm5, %ymm5	# Vector accumulator for B*x
	vpxor	%xmm6, %xmm6, %xmm6	# Scalar accumulator for A*x tail
	vpxor	%xmm7, %xmm7, %xmm7	# Scalar accumulator for B*x tail

	movq	%r15, %rcx		# rcx = n (loop counter)
	xorl	%edx, %edx		# rdx = j = 0

.L_inner:
	cmpq	$4, %rcx
	jb	.L_tail

	# Load 4 elements of x[j..j+3]
	vmovupd	(%rbx,%rdx,8), %ymm0

	# Load 4 elements of A[i][j..j+3] and accumulate
	vmovupd	(%rsi,%rdx,8), %ymm2
	vfmadd231pd %ymm0, %ymm2, %ymm4

	# Load 4 elements of B[i][j..j+3] and accumulate
	vmovupd	(%rdi,%rdx,8), %ymm3
	vfmadd231pd %ymm0, %ymm3, %ymm5

	addq	$4, %rdx
	subq	$4, %rcx
	jmp	.L_inner

.L_tail:
	testq	%rcx, %rcx
	jz	.L_reduce

.L_scalar_loop:
	# Handle remaining elements (< 4) using scalar operations
	vmovsd	(%rbx,%rdx,8), %xmm0	# x[j]

	vmovsd	(%rsi,%rdx,8), %xmm2	# A[i][j]
	vfmadd231sd %xmm0, %xmm2, %xmm6

	vmovsd	(%rdi,%rdx,8), %xmm3	# B[i][j]
	vfmadd231sd %xmm0, %xmm3, %xmm7

	incq	%rdx
	decq	%rcx
	jnz	.L_scalar_loop

.L_reduce:
	# Horizontal reduction of accumulators
	# Sum ymm4 and ymm5, and add scalar tails

	# Reduce A accumulator (ymm4 -> xmm4)
	vextractf128 $1, %ymm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4	# xmm4 = 2x2 sums
	vhaddpd	%xmm4, %xmm4, %xmm4	# xmm4 = total sum of 4 elements
	vaddsd	%xmm6, %xmm4, %xmm4	# Add scalar tail accumulator

	# Reduce B accumulator (ymm5 -> xmm5)
	vextractf128 $1, %ymm5, %xmm3
	vaddpd	%xmm3, %xmm5, %xmm5	# xmm5 = 2x2 sums
	vhaddpd	%xmm5, %xmm5, %xmm5	# xmm5 = total sum of 4 elements
	vaddsd	%xmm7, %xmm5, %xmm5	# Add scalar tail accumulator

	# Store tmp[i] = sum(A[i][j] * x[j])
	vmovsd	%xmm4, (%r14,%r8,8)

	# Calculate y[i] = alpha * tmp[i] + beta * sum(B[i][j] * x[j])
	vmulsd	%xmm10, %xmm4, %xmm4	# ymm10 lower lane = alpha
	vfmadd231sd %xmm11, %xmm5, %xmm4 # ymm11 lower lane = beta
	vmovsd	%xmm4, (%rax,%r8,8)

	incq	%r8
	jmp	.L_outer

.L_done:
	vzeroupper

	# Epilogue: Restore callee-saved registers and return
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

