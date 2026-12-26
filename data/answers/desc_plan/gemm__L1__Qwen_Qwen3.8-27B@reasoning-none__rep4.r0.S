	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Prologue
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Argument mapping (System V ABI)
	# %rdi: ni, %rsi: nj, %rdx: nk
	# %rcx: alpha (xmm0), %r8: beta (xmm1)
	# %r9: C, stack+8: A, stack+16: B

	# Move stack arguments to registers
	movq	8(%rsp),	%r9		# r9 will be C, but we need to preserve r9's original value?
	# Wait, r9 is C. We need to save it.
	# Let's re-evaluate register allocation to avoid clobbering too much or complex swaps.
	
	# Let's use a cleaner mapping:
	# Save callee saved: rbx, rbp, r12-r15, r10, r11 (used as scratch)
	
	# Arguments:
	# ni -> %rdi
	# nj -> %rsi
	# nk -> %rdx
	# alpha -> %xmm0
	# beta -> %xmm1
	# C -> %r9
	# A -> 8(%rsp) (after pushes, stack pointer changed, need to adjust)
	# B -> 16(%rsp)
	
	# Since we pushed 8 registers, the stack arguments are now at 8+8*8 = 72(%rsp) and 16+8*8 = 80(%rsp).
	# Let's reload them into safe registers.
	movq	%rdi,	%rbp		# rbp = ni
	movq	%rsi,	%rbx		# rbx = nj
	movq	%rdx,	%r14		# r14 = nk
	
	# Load A and B pointers
	# Original stack layout before pushes:
	# 0: ret addr
	# 8: A
	# 16: B
	# After 8 pushes (64 bytes), the original stack frame is shifted.
	# The saved registers are at 0(%rsp) to 56(%rsp).
	# The original stack arguments are at 64(%rsp) and 72(%rsp).
	movq	64(%rsp),	%r10		# r10 = A
	movq	72(%rsp),	%r11		# r11 = B
	movq	%r9,	%r12		# r12 = C (base pointer for C)
	
	# Initialize loop counters
	movq	$0,	%r13		# r13 = i (outer loop counter)
	
	# Prepare SIMD constants
	# alpha is in %xmm0, beta is in %xmm1
	vpbroadcastsd	%xmm0,	%ymm2		# ymm2 = alpha
	vpbroadcastsd	%xmm1,	%ymm3		# ymm3 = beta
	
	# Outer loop: i from 0 to ni-1
.L_outer_loop:
	cmpq	%rbp,	%r13
	jae	.L_end_outer
	
	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r13,	%rax
	mulq	%rbx,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%rax		# rax = C_row_ptr
	
	movq	%r13,	%rcx
	mulq	%r14,	%rcx			# rcx = i * nk
	shlq	$3,	%rcx			# rcx = i * nk * 8
	lea	(%r10, %rcx),	%rcx		# rcx = A_row_ptr
	
	# Phase 1: Scale C[i][j] by beta
	movq	$0,	%r15			# r15 = j
	movq	%rbx,	%r8			# r8 = nj (for loop bounds)
	
	# Vector scaling loop (4 doubles)
.L_scale_vec:
	movq	%r15,	%rax
	addq	$4,	%rax
	cmpq	%r8,	%rax
	jb	.L_scale_tail_vec_start		# if j+4 > nj, go to scalar tail
	# Wait, condition is j+4 <= nj.
	# If j+4 > nj, exit.
	# So if rax > r8, exit.
	cmpq	%r8,	%rax
	ja	.L_scale_scalar_start
	# Load C[j..j+3]
	movups	(%r12, %r15, 8),	%ymm0
	# Multiply by beta
	mulpd	%ymm3,	%ymm0
	# Store back
	movups	%ymm0,	(%r12, %r15, 8)
	addq	$4,	%r15
	jmp	.L_scale_vec

.L_scale_tail_vec_start:
	# Scalar tail for scaling
.L_scale_scalar_start:
	cmpq	%r8,	%r15
	je	.L_scale_done
	# Load C[j]
	movsd	(%r12, %r15, 8),	%xmm0
	mulsd	%xmm1,	%xmm0
	movsd	%xmm0,	(%r12, %r15, 8)
	addq	$1,	%r15
	jmp	.L_scale_scalar_start

.L_scale_done:
	
	# Phase 2: GEMM inner loop (k)
	movq	$0,	%r15			# r15 = k
	movq	%r14,	%r8			# r8 = nk (for loop bounds)
	
.L_k_loop:
	cmpq	%r8,	%r15
	jae	.L_k_loop_done
	
	# Load A[i][k]
	# A_row is in %rcx
	movsd	(%rcx, %r15, 8),	%xmm4		# xmm4 = A[i][k]
	vpbroadcastsd	%xmm4,	%ymm4		# ymm4 = A[i][k]
	mulpd	%ymm2,	%ymm4		# ymm4 = alpha * A[i][k]
	# Store scalar factor in xmm5 for tail
	# The low 64 bits of ymm4 contain the factor.
	# Let's just use the low part or compute separately.
	# movsd %xmm4, %xmm5 is not possible directly from ymm to xmm in one instruction without temp, 
	# but we can just use the low xmm part for scalar ops if we ensure it's correct.
	# Actually, vpbroadcastsd fills all lanes with the same value, so low 64 bits is correct.
	# We will use %xmm4 (low part) for scalar operations in the tail.
	
	# B_row = B + k * nj * 8
	movq	%r15,	%rax
	mulq	%rbx,	%rax			# rax = k * nj
	shlq	$3,	%rax			# rax = k * nj * 8
	lea	(%r11, %rax),	%rax		# rax = B_row_ptr
	
	# Inner loop: j from 0 to nj-1
	movq	$0,	%rcx			# rcx = j
	movq	%rbx,	%rdx			# rdx = nj (limit)
	
.L_j_loop_vec:
	movq	%rcx,	%r11
	addq	$4,	%r11
	cmpq	%rdx,	%r11
	ja	.L_j_loop_scalar_start
	# Load C[j..j+3]
	movups	(%r12, %rcx, 8),	%ymm0
	# Load B[j..j+3]
	movups	(%rax, %rcx, 8),	%ymm1
	# C += (alpha * A[i][k]) * B
	mulpd	%ymm4,	%ymm1
	addpd	%ymm1,	%ymm0
	# Store C
	movups	%ymm0,	(%r12, %rcx, 8)
	addq	$4,	%rcx
	jmp	.L_j_loop_vec

.L_j_loop_scalar_start:
	cmpq	%rdx,	%rcx
	je	.L_j_loop_done
	# Load C[j]
	movsd	(%r12, %rcx, 8),	%xmm0
	# Load B[j]
	movsd	(%rax, %rcx, 8),	%xmm1
	# C += factor * B
	# factor is in low 64 bits of %xmm4 (which is part of %ymm4)
	mulsd	%xmm4,	%xmm1
	addsd	%xmm1,	%xmm0
	movsd	%xmm0,	(%r12, %rcx, 8)
	addq	$1,	%rcx
	jmp	.L_j_loop_scalar_start

.L_j_loop_done:
	addq	$1,	%r15
	jmp	.L_k_loop

.L_k_loop_done:
	addq	$1,	%r13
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
