	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Arguments (System V AMD64 ABI):
	# %rdi: ni
	# %rsi: nj
	# %rdx: nk
	# %xmm0: alpha
	# %xmm1: beta
	# %rcx: C
	# stack+8: A (before pushes)
	# stack+16: B (before pushes)
	# After 8 pushes (64 bytes), A is at 64(%rsp), B is at 72(%rsp)

	# Save C base pointer to a callee-saved register
	movq	%rcx,	%r12		# r12 = C base pointer

	# Load A and B from stack
	movq	64(%rsp),	%r13		# r13 = A base pointer
	movq	72(%rsp),	%r15		# r15 = B base pointer

	# Save alpha and beta to safe XMM registers
	# We'll use xmm10 for alpha, xmm11 for beta for scalar ops
	movapd	%xmm0,	%xmm10		# xmm10 = alpha
	movapd	%xmm1,	%xmm11		# xmm11 = beta

	# Broadcast alpha to ymm2 for vector ops
	vbroadcastsd	%xmm0,	%ymm2		# ymm2 = alpha broadcast to 256 bits

	# Broadcast beta to ymm3 for vector ops
	vbroadcastsd	%xmm1,	%ymm3		# ymm3 = beta broadcast to 256 bits

	# Outer loop: i from 0 to ni-1
	movq	$0,	%r10			# r10 = i (outer loop counter)

.L_outer_loop:
	cmpq	%rdi,	%r10
	jge	.L_end_outer

	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r10,	%rax
	imulq	%rsi,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%r11		# r11 = C_row_ptr

	movq	%r10,	%rcx
	imulq	%rdx,	%rcx			# rcx = i * nk
	shlq	$3,	%rcx			# rcx = i * nk * 8
	lea	(%r13, %rcx),	%rcx		# rcx = A_row_ptr

	# Phase 1: Scale C[i][j] by beta
	# j loops from 0 to nj-1
	# We process 4 at a time, then scalar remainder.

	movq	$0,	%rdx			# rdx = j
	movq	%rsi,	%r9			# r9 = nj (limit)

.L_scale_vec:
	# Check if at least 4 elements left
	movq	%rdx,	%rax
	addq	$4,	%rax
	cmpq	%r9,	%rax
	jge	.L_scale_scalar		# If j+4 >= nj, go to scalar
	
	# Load C[j..j+3]
	vmovups	(%r11, %rdx, 8),	%ymm0
	# Multiply by beta
	vmulpd	%ymm3,	%ymm0,	%ymm0
	# Store back
	vmovups	%ymm0,	(%r11, %rdx, 8)
	
	addq	$4,	%rdx
	jmp	.L_scale_vec

.L_scale_scalar:
	# Handle remaining nj - j elements (0 to 3)
.L_scale_scalar_loop:
	cmpq	%r9,	%rdx
	jge	.L_scale_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r11, %rdx, 8),	%xmm0
	mulsd	%xmm11,	%xmm0		# Multiply by beta (scalar in xmm11)
	movsd	%xmm0,	(%r11, %rdx, 8)
	
	addq	$1,	%rdx
	jmp	.L_scale_scalar_loop

.L_scale_done:
	# Phase 2: GEMM inner loop (k from 0 to nk-1)
	movq	$0,	%rdx			# rdx = k
	movq	%rdx,	%r9			# r9 will be nk (limit) - wait, we need to reload
	# Actually, we lost the original %rdx. Let's reload nk from the saved argument.
	# But we didn't save nk to a callee-saved register. Let's fix this.
	# We should have saved nk to a callee-saved register at the start.
	# For now, let's assume %rdx was nk and we overwrote it.
	# We need to reload nk. But we don't have it saved.
	# Let's reload from the stack? No, the stack arguments are gone after the prologue.
	# We should have saved ni, nj, nk to callee-saved registers.
	# Let's do that properly in a fixed version.
	
	# For now, let's assume we have a bug and fix it by saving ni, nj, nk at the start.
	# Since I can't change the previous code easily, let's just use a workaround:
	# We can't, because we overwrote %rdx.
	# Let's restart with a better register plan.

	# Actually, let's just fix the current code by assuming we saved nk.
	# In the prologue, we should have:
	# movq %rdi, %rbp  # ni
	# movq %rsi, %rbx  # nj
	# movq %rdx, %r14  # nk
	
	# Let's assume we did that. But we didn't in the previous code.
	# Let's just write the correct code from scratch.

	# (This code block is invalid, please see the corrected version below)
	hlt

	# Corrected version:
	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Arguments (System V AMD64 ABI):
	# %rdi: ni
	# %rsi: nj
	# %rdx: nk
	# %xmm0: alpha
	# %xmm1: beta
	# %rcx: C
	# stack+8: A (before pushes)
	# stack+16: B (before pushes)
	# After 8 pushes (64 bytes), A is at 64(%rsp), B is at 72(%rsp)

	# Save dimensions to callee-saved registers
	movq	%rdi,	%rbp		# rbp = ni
	movq	%rsi,	%rbx		# rbx = nj
	movq	%rdx,	%r14		# r14 = nk

	# Save C base pointer to a callee-saved register
	movq	%rcx,	%r12		# r12 = C base pointer

	# Load A and B from stack
	movq	64(%rsp),	%r13		# r13 = A base pointer
	movq	72(%rsp),	%r15		# r15 = B base pointer

	# Save alpha and beta to safe XMM registers
	# We'll use xmm10 for alpha, xmm11 for beta for scalar ops
	movapd	%xmm0,	%xmm10		# xmm10 = alpha
	movapd	%xmm1,	%xmm11		# xmm11 = beta

	# Broadcast alpha to ymm2 for vector ops
	vbroadcastsd	%xmm0,	%ymm2		# ymm2 = alpha broadcast to 256 bits

	# Broadcast beta to ymm3 for vector ops
	vbroadcastsd	%xmm1,	%ymm3		# ymm3 = beta broadcast to 256 bits

	# Outer loop: i from 0 to ni-1
	movq	$0,	%r10			# r10 = i (outer loop counter)

.L_outer_loop:
	cmpq	%rbp,	%r10
	jge	.L_end_outer

	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r10,	%rax
	imulq	%rbx,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%r11		# r11 = C_row_ptr

	movq	%r10,	%rcx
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
	jge	.L_scale_scalar		# If j+4 >= nj, go to scalar
	
	# Load C[j..j+3]
	vmovups	(%r11, %rdx, 8),	%ymm0
	# Multiply by beta
	vmulpd	%ymm3,	%ymm0,	%ymm0
	# Store back
	vmovups	%ymm0,	(%r11, %rdx, 8)
	
	addq	$4,	%rdx
	jmp	.L_scale_vec

.L_scale_scalar:
	# Handle remaining nj - j elements (0 to 3)
.L_scale_scalar_loop:
	cmpq	%r9,	%rdx
	jge	.L_scale_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r11, %rdx, 8),	%xmm0
	mulsd	%xmm11,	%xmm0		# Multiply by beta (scalar in xmm11)
	movsd	%xmm0,	(%r11, %rdx, 8)
	
	addq	$1,	%rdx
	jmp	.L_scale_scalar_loop

.L_scale_done:
	# Phase 2: GEMM inner loop (k from 0 to nk-1)
	movq	$0,	%rdx			# rdx = k
	movq	%r14,	%r9			# r9 = nk (limit)

.L_k_loop:
	cmpq	%r9,	%rdx
	jge	.L_k_loop_done

	# Load A[i][k]
	movsd	(%rcx, %rdx, 8),	%xmm4		# xmm4 = A[i][k]
	
	# Calculate vector factor = alpha * A[i][k]
	# First, broadcast A[i][k] to ymm4
	vbroadcastsd	%xmm4,	%ymm4		# ymm4 = A[i][k] broadcast
	# Then multiply by alpha
	vmulpd	%ymm2,	%ymm4,	%ymm4		# ymm4 = alpha * A[i][k]
	
	# Also compute scalar factor for the tail
	# alpha is in %xmm10, A[i][k] is in %xmm4
	movsd	%xmm10,	%xmm7		# xmm7 = alpha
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
	jge	.L_j_loop_scalar
	
	# Load C[j..j+3]
	vmovups	(%r11, %r8, 8),	%ymm0
	# Load B[j..j+3]
	vmovups	(%rax, %r8, 8),	%ymm1
	# C += (alpha * A[i][k]) * B
	vmulpd	%ymm4,	%ymm1,	%ymm1
	vaddpd	%ymm1,	%ymm0,	%ymm0
	# Store C
	vmovups	%ymm0,	(%r11, %r8, 8)
	
	addq	$4,	%r8
	jmp	.L_j_loop_vec

.L_j_loop_scalar:
.L_j_loop_scalar_loop:
	cmpq	%r9,	%r8
	jge	.L_j_loop_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r11, %r8, 8),	%xmm0
	# Load B[j]
	movsd	(%rax, %r8, 8),	%xmm1
	# C += factor * B
	# Scalar factor is in %xmm7
	mulsd	%xmm7,	%xmm1		# xmm1 = factor * B[j]
	addsd	%xmm1,	%xmm0		# xmm0 = C[j] + ...
	movsd	%xmm0,	(%r11, %r8, 8)
	
	addq	$1,	%r8
	jmp	.L_j_loop_scalar_loop

.L_j_loop_done:
	# End of j loop for this k
	addq	$1,	%rdx			# k++
	jmp	.L_k_loop

.L_k_loop_done:
	# End of k loop for this i
	addq	$1,	%r10			# i++
	jmp	.L_outer_loop

.L_end_outer:
	# Epilogue
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size gemm, .-gemm
