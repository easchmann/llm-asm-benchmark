	.section .text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save arguments
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rcx, %r14		# r14 = A
	movq	%r8,	%r15		# r15 = B

	# Compute strides
	movq	%r12, %rbp
	shlq	$3, %rbp		# rbp = m * 8 (stride for A rows)
	movq	%r13, %r10
	shlq	$3, %r10		# r10 = n * 8 (stride for B rows)

	# Broadcast alpha
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	xorq	%rdi, %rdi

.Louter:
	cmpq	%r12, %rdi
	jge	.Ldone

	# Compute base pointer for B row i
	movq	%rdi, %rax
	imulq	%r10, %rax
	addq	%r15, %rax		# rax = B + i * n * 8 (base of B row i)

	# j = 0
	xorq	%rsi, %rsi

.Ljvec:
	# Check if we can process 4 more doubles
	cmpq	%r13, %rsi
	jge	.Ljtail

	# Compute pointer to B[i][rsi]
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %rax		# rax = rsi * 8
	movq	%r15, %rcx		# save B base
	addq	%r10, %rcx		# rcx = B + n*8 (this is wrong, we need B[i][rsi])
	# Let's recompute: B[i][rsi] = B + i*n*8 + rsi*8
	# We have rax = i*n*8 + rsi*8? No, rax was just rsi*8 above.
	# Let's use a clean computation.
	movq	%rdi, %rax
	imulq	%r10, %rax		# rax = i * n * 8
	addq	%r13, %rax		# no, r13 is n, not offset.
	# Correct:
	movq	%rdi, %rax
	imulq	%r10, %rax		# rax = i * n * 8
	movq	%rsi, %rcx
	shlq	$3, %rcx		# rcx = rsi * 8
	addq	%rcx, %rax		# rax = i*n*8 + rsi*8
	addq	%r15, %rax		# rax = B[i][rsi]

	movq	%rax, %r11		# r11 = pointer to B[i][rsi]

	# Load accumulator
	vmovupd	(%r11), %ymm2

	# k = i + 1
	movq	%rdi, %rbx
	incq	%rbx

	# If k >= m, skip k-loop
	cmpq	%r12, %rbx
	jge	.Lalpha_store

	# Compute pointer to A[k][i] where k = i+1
	# A[k][i] = A + k * m * 8 + i * 8
	movq	%rbx, %rax
	imulq	%rbp, %rax		# rax = k * m * 8
	movq	%rdi, %rcx
	shlq	$3, %rcx		# rcx = i * 8
	addq	%rcx, %rax		# rax = k*m*8 + i*8
	addq	%r14, %rax		# rax = A[k][i]
	movq	%rax, %r9		# r9 = pointer to A[k][i]

	# Compute pointer to B[k][rsi] where k = i+1
	# B[k][rsi] = B + k * n * 8 + rsi * 8
	movq	%rbx, %rax
	imulq	%r10, %rax		# rax = k * n * 8
	movq	%rsi, %rcx
	shlq	$3, %rcx		# rcx = rsi * 8
	addq	%rcx, %rax		# rax = k*n*8 + rsi*8
	addq	%r15, %rax		# rax = B[k][rsi]
	movq	%rax, %r8		# r8 = pointer to B[k][rsi]

.Lkloop:
	# Load A[k][i]
	movsd	(%r9), %xmm3
	vbroadcastsd	%xmm3, %ymm3

	# Load B[k][rsi .. rsi+3]
	vmovupd	(%r8), %ymm1

	# acc += A_scalar * B_vec
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	# Advance pointers and k
	addq	%rbp, %r9		# A_ptr += m*8
	addq	%r10, %r8		# B_ptr += n*8
	incq	%rbx

	cmpq	%r12, %rbx
	jl	.Lkloop

.Lalpha_store:
	# Multiply by alpha and store
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11)

	# Next j block
	addq	$4, %rsi
	jmp	.Ljvec

.Ljtail:
	# Scalar tail for remaining elements
.Ljtail_start:
	cmpq	%r13, %rsi
	jge	.Lnext_i

	# Compute pointer to B[i][rsi]
	movq	%rdi, %rax
	imulq	%r10, %rax
	movq	%rsi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	addq	%r15, %rax
	movq	%rax, %r11		# r11 = B[i][rsi]

	# Load accumulator
	movsd	(%r11), %xmm2

	# k = i + 1
	movq	%rdi, %rbx
	incq	%rbx
	cmpq	%r12, %rbx
	jge	.Ltail_alpha_store

	# Compute A[k][i] pointer
	movq	%rbx, %rax
	imulq	%rbp, %rax
	movq	%rdi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	addq	%r14, %rax
	movq	%rax, %r9

	# Compute B[k][rsi] pointer
	movq	%rbx, %rax
	imulq	%r10, %rax
	movq	%rsi, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	addq	%r15, %rax
	movq	%rax, %r8

.Ltail_kloop:
	movsd	(%r9), %xmm3
	movsd	(%r8), %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm2

	addq	%rbp, %r9
	addq	%r10, %r8
	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Ltail_kloop

.Ltail_alpha_store:
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%r11)

	addq	$1, %rsi
	jmp	.Ljtail_start

.Lnext_i:
	addq	$1, %rdi
	jmp	.Louter

.Ldone:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size trmm, .-trmm
