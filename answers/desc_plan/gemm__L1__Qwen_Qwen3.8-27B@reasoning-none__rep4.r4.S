	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V AMD64 ABI):
	# %rdi: ni
	# %rsi: nj
	# %rdx: nk
	# %xmm0: alpha
	# %xmm1: beta
	# %r9: C
	# stack+8: A (before pushes)
	# stack+16: B (before pushes)
	# After 6 pushes (48 bytes), A is at 48(%rsp), B is at 56(%rsp)

	# Map arguments to callee-saved registers to preserve them
	movq	%rdi,	%rbp		# rbp = ni
	movq	%rsi,	%rbx		# rbx = nj
	movq	%rdx,	%r14		# r14 = nk
	movq	%r9,	%r12		# r12 = C base pointer

	# Load A and B from stack
	movq	48(%rsp),	%r13		# r13 = A base pointer
	movq	56(%rsp),	%r15		# r15 = B base pointer

	# Save alpha and beta to safe registers to use in scalar tails later
	# %xmm5 will hold alpha
	# %xmm6 will hold beta (though we use ymm3 for vector beta, we need scalar beta for scale scalar loop? 
	# Actually, in scale scalar loop, we use beta. So we need scalar beta too.
	# Let's use %xmm5 for alpha, %xmm6 for beta.
	movapd	%xmm0,	%xmm5		# xmm5 = alpha
	movapd	%xmm1,	%xmm6		# xmm6 = beta

	# Prepare SIMD constants
	# Broadcast alpha to %ymm2
	movapd	%xmm0,	%xmm8
	shufpd	$0,	%xmm8,	%xmm8		# xmm8 = [alpha, alpha]
	vinsertf128	$1,	%xmm8,	%ymm2,	%ymm2	# ymm2 = [alpha, alpha, alpha, alpha]

	# Broadcast beta to %ymm3
	movapd	%xmm1,	%xmm9
	shufpd	$0,	%xmm9,	%xmm9		# xmm9 = [beta, beta]
	vinsertf128	$1,	%xmm9,	%ymm3,	%ymm3	# ymm3 = [beta, beta, beta, beta]

	# Outer loop: i from 0 to ni-1
	movq	$0,	%r11			# r11 = i (outer loop counter)

.L_outer_loop:
	cmpq	%rbp,	%r11
	jae	.L_end_outer

	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r11,	%rax
	imulq	%rbx,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%r10		# r10 = C_row_ptr

	movq	%r11,	%rcx
	imulq	%r14,	%rcx			# rcx = i * nk
	shlq	$3,	%rcx			# rcx = i * nk * 8
	lea	(%r13, %rcx),	%rcx		# rcx = A_row_ptr

	# Phase 1: Scale C[i][j] by beta
	# j loops from 0 to nj-1
	# We process 4 at a time, then scalar remainder.

	movq	$0,	%rdx			# rdx = j
	movq	%rbx,	%r9			# r9 = nj (limit)

.L_scale_vec:
	# Check if at least 4 elements left
	movq	%rdx,	%rax
	addq	$4,	%rax
	cmpq	%r9,	%rax
	jae	.L_scale_scalar		# If j+4 >= nj, go to scalar
	
	# Load C[j..j+3]
	vmovups	(%r10, %rdx, 8),	%ymm0
	# Multiply by beta
	vmulpd	%ymm3,	%ymm0,	%ymm0
	# Store back
	vmovups	%ymm0,	(%r10, %rdx, 8)
	
	addq	$4,	%rdx
	jmp	.L_scale_vec

.L_scale_scalar:
	# Handle remaining nj - j elements (0 to 3)
.L_scale_scalar_loop:
	cmpq	%r9,	%rdx
	jae	.L_scale_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r10, %rdx, 8),	%xmm0
	mulsd	%xmm6,	%xmm0		# Multiply by beta (scalar in xmm6)
	movsd	%xmm0,	(%r10, %rdx, 8)
	
	addq	$1,	%rdx
	jmp	.L_scale_scalar_loop

.L_scale_done:
	# Phase 2: GEMM inner loop (k from 0 to nk-1)
	movq	$0,	%rdx			# rdx = k
	movq	%r14,	%r9			# r9 = nk (limit)

.L_k_loop:
	cmpq	%r9,	%rdx
	jae	.L_k_loop_done

	# Load A[i][k]
	movsd	(%rcx, %rdx, 8),	%xmm4		# xmm4 = A[i][k]
	
	# Broadcast A[i][k] to %ymm4
	movapd	%xmm4,	%xmm8
	shufpd	$0,	%xmm8,	%xmm8		# xmm8 = [A[i][k], A[i][k]]
	vinsertf128	$1,	%xmm8,	%ymm4,	%ymm4	# ymm4 = [A[i][k], ...]
	
	# Calculate vector factor = alpha * A[i][k]
	vmulpd	%ymm2,	%ymm4,	%ymm4		# ymm4 = alpha * A[i][k]
	
	# Also compute scalar factor for the tail
	# alpha is in %xmm5, A[i][k] is in %xmm4
	movsd	%xmm5,	%xmm7		# xmm7 = alpha
	mulsd	%xmm4,	%xmm7		# xmm7 = alpha * A[i][k] (scalar)

	# B_row = B + k * nj * 8
	movq	%rdx,	%rax
	imulq	%rbx,	%rax			# rax = k * nj
	shlq	$3,	%rax			# rax = k * nj * 8
	lea	(%r15, %rax),	%rax		# rax = B_row_ptr

	# Inner loop: j from 0 to nj-1
	movq	$0,	%r8			# r8 = j
	movq	%rbx,	%r9			# r9 = nj (limit)

.L_j_loop_vec:
	# Check if at least 4 elements left
	movq	%r8,	%rax
	addq	$4,	%rax
	cmpq	%r9,	%rax
	jae	.L_j_loop_scalar
	
	# Load C[j..j+3]
	vmovups	(%r10, %r8, 8),	%ymm0
	# Load B[j..j+3]
	vmovups	(%rax, %r8, 8),	%ymm1
	# C += (alpha * A[i][k]) * B
	vmulpd	%ymm4,	%ymm1,	%ymm1
	vaddpd	%ymm1,	%ymm0,	%ymm0
	# Store C
	vmovups	%ymm0,	(%r10, %r8, 8)
	
	addq	$4,	%r8
	jmp	.L_j_loop_vec

.L_j_loop_scalar:
.L_j_loop_scalar_loop:
	cmpq	%r9,	%r8
	jae	.L_j_loop_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r10, %r8, 8),	%xmm0
	# Load B[j]
	movsd	(%rax, %r8, 8),	%xmm1
	# C += factor * B
	# Scalar factor is in %xmm7
	mulsd	%xmm7,	%xmm1		# xmm1 = factor * B[j]
	addsd	%xmm1,	%xmm0		# xmm0 = C[j] + ...
	movsd	%xmm0,	(%r10, %r8, 8)
	
	addq	$1,	%r8
	jmp	.L_j_loop_scalar_loop

.L_j_loop_done:
	# End of j loop for this k
	addq	$1,	%rdx			# k++
	jmp	.L_k_loop

.L_k_loop_done:
	# End of k loop for this i
	addq	$1,	%r11			# i++
	jmp	.L_outer_loop

.L_end_outer:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size gemm, .-gemm
