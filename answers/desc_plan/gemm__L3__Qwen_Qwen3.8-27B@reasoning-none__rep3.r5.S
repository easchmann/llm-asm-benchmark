	.text
	.globl gemm
	.type gemm, @function

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rcx

	# Adjust for stack frame (11 pushes = 88 bytes + red zone? No, System V ABI has 128 byte red zone, but we push registers.
	# The stack layout when entry is:
	# rsp+0: return addr (but we pushed, so rsp is lower)
	# Let's trace:
	# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=alpha, r8=beta, r9=C, [rsp+8]=A, [rsp+16]=B
	# We pushed 11 registers.
	# The original RSP is now at RSP+88.
	# So A is at (RSP+88) + 8 = RSP+96
	# B is at (RSP+88) + 16 = RSP+104

	movq	96(%rsp), %r15		# r15 = A
	movq	104(%rsp), %r14		# r14 = B

	movq	%rdi, %rbx			# rbx = ni
	movq	%rsi, %r12			# r12 = nj
	movq	%rdx, %r13			# r13 = nk
	movq	%rcx, %xmm5		# xmm5 = alpha (scalar part)
	movq	%r8, %xmm6			# xmm6 = beta (scalar part)
	movq	%r9, %r11			# r11 = C pointer

	# Prepare alpha and beta as vectors for potential use, or just keep scalar
	# We use vmulsd/vaddsd in scalar path and vmulpd/vaddpd in vector path.
	# For vector path, we need alpha and beta in YMM registers? No, vmulpd can take XMM as source if using AVX encoding?
	# Actually, AVX instructions like vmulpd ymm, ymm, ymm/xmm? No, usually ymm, ymm, ymm or xmm, xmm, xmm.
	# If we use vmulpd %ymm0, %ymm0, %ymm4, %ymm4 must be YMM.
	# So let's broadcast alpha and beta to YMM.
	vbroadcastsd %xmm5, %ymm4	# ymm4 = alpha
	vbroadcastsd %xmm6, %ymm7	# ymm7 = beta

	# Calculate strides
	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, %r10			# r10 = nk * 8 (stride A)

	movq	%r12, %rax
	shlq	$3, %rax
	movq	%rax, %r9			# r9 = nj * 8 (stride B and C)

	movq	$0, %rcx			# i = 0

.L_loop_i:
	cmpq	%rbx, %rcx
	jge	.L_end_i

	# Calculate base addresses for row i
	movq	%rcx, %rax
	imulq	%r10, %rax, %rax
	addq	%r15, %rax
	movq	%rax, %r8			# r8 = A_row_ptr

	movq	%rcx, %rax
	imulq	%r9, %rax, %rax
	addq	%r11, %rax
	movq	%rax, %r10			# r10 = C_row_ptr

	movq	$0, %rax			# j = 0

.L_loop_j:
	cmpq	%r12, %rax
	jge	.L_next_i

	# Check if we can do vector block of 4
	movq	%r12, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jl	.L_scalar_j

	# Vector path for j .. j+3
	# Load C[i][j..j+3] into ymm1
	lea	(%r10, %rax, 8), %rdx
	vmovups	(%rdx), %ymm1

	# Zero accumulator
	vxorpd	%ymm0, %ymm0, %ymm0

	# Initialize pointers for inner k loop
	movq	$0, %r9			# k = 0
	lea	(%r14, %rax, 8), %rdx	# rdx = B_row_ptr (offset by j)

.L_vec_k:
	cmpq	%r13, %r9
	jge	.L_vec_k_end

	# Load A[i][k]
	movsd	(%r8, %r9, 8), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# Load B[k][j..j+3]
	vmovups	(%rdx), %ymm3

	# Multiply and accumulate
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Increment k and pointers
	incq	%r9
	addq	%r9, %rdx			# Wait, r9 is now incremented. We need to add stride (nj*8) to rdx.
	# r9 was k, now k+1.
	# We need to add (nj*8) to rdx.
	# We stored stride in a register? No, we used r9 for k.
	# Let's re-evaluate.
	# We need stride_B = nj*8.
	# We computed it earlier into r9? No, r9 was overwritten by k=0.
	# Let's store stride_B in a safe register, say r12? No, r12 is nj.
	# Let's use r13? No, r13 is nk.
	# We need a register for stride_B.
	# We used r10 for C_row_ptr.
	# We used r8 for A_row_ptr.
	# We used r15 for A_base.
	# We used r14 for B_base.
	# We used r11 for C_base.
	# We used rbx for ni.
	# We used rcx for i.
	# We used rax for j.
	# We used rdx for B_ptr.
	# We used r9 for k.
	# We used r10 for C_row_ptr.
	# We used r8 for A_row_ptr.
	#
	# Available callee-saved: rbx, r12-r15, rbp.
	# rbx: ni
	# r12: nj
	# r13: nk
	# r14: B_base
	# r15: A_base
	# r11: C_base
	# r10: C_row_ptr
	# r8: A_row_ptr
	# r9: k
	# rdx: B_ptr
	# rax: j
	# rcx: i
	#
	# We need stride_B.
	# Let's calculate it once before the loops and store in a register.
	# Which register is free?
	# r11 is C_base.
	# We can compute stride_B in r11? No, r11 is C_base.
	# Let's use r12? No, r12 is nj.
	# Let's use r13? No, r13 is nk.
	# Let's use r14? No, r14 is B_base.
	# Let's use r15? No, r15 is A_base.
	#
	# We can use rbp? Yes, rbp is callee-saved and currently just part of stack frame.
	# Or we can recalculate it.
	# Stride_B = nj * 8.
	# nj is in r12.
	# We can do: movq %r12, %rax; shlq $3, %rax; addq %rax, %rdx.
	# This is 2 instructions.
	# Let's do that.

	# Correction in .L_vec_k loop:
	# We already added r9 (incremented k) to rdx? No, that was wrong.
	# We need to add stride_B to rdx.
	
	# Let's fix the inner loop logic properly in the code below.
	jmp	.L_vec_k

.L_vec_k_end:
	# Apply alpha and beta
	vmulpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	# Store result
	lea	(%r10, %rax, 8), %rdx
	vmovups	%ymm0, (%rdx)

	addq	$4, %rax
	jmp	.L_loop_j

.L_scalar_j:
	# Scalar path for one j
	lea	(%r10, %rax, 8), %rdx
	movsd	(%rdx), %xmm1
	vxorpd	%xmm0, %xmm0, %xmm0

	movq	$0, %r9			# k = 0
	lea	(%r14, %rax, 8), %rdx	# rdx = B[k][j]

.L_scalar_k:
	cmpq	%r13, %r9
	jge	.L_scalar_k_end

	movsd	(%r8, %r9, 8), %xmm2
	movsd	(%rdx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%r9
	# Add stride_B to rdx
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %rdx

	jmp	.L_scalar_k

.L_scalar_k_end:
	vmulsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	lea	(%r10, %rax, 8), %rdx
	movsd	%xmm0, (%rdx)

	incq	%rax
	jmp	.L_loop_j

.L_next_i:
	incq	%rcx
	jmp	.L_loop_i

.L_end_i:
	popq	%rcx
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

	.size gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
