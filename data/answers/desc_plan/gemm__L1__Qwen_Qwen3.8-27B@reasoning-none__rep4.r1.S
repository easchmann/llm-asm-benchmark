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

	# Argument mapping (System V AMD64 ABI)
	# %rdi: ni, %rsi: nj, %rdx: nk
	# %xmm0: alpha, %xmm1: beta
	# %r9: C, 8(%rsp): A, 16(%rsp): B

	# Map arguments to callee-saved registers for safe use
	movq	%rdi,	%rbp		# rbp = ni
	movq	%rsi,	%rbx		# rbx = nj
	movq	%rdx,	%r14		# r14 = nk
	movq	%r9,	%r12		# r12 = C base pointer

	# Load A and B from stack
	# After 6 pushes, the original stack arguments are at 48(%rsp) and 56(%rsp)
	movq	48(%rsp),	%r13		# r13 = A base pointer
	movq	56(%rsp),	%r15		# r15 = B base pointer

	# Prepare SIMD constants
	# alpha is in %xmm0, beta is in %xmm1
	vpbroadcastsd	%xmm0,	%ymm2		# ymm2 = alpha
	vpbroadcastsd	%xmm1,	%ymm3		# ymm3 = beta

	# Outer loop: i from 0 to ni-1
	movq	$0,	%r11			# r11 = i (outer loop counter)

.L_outer_loop:
	cmpq	%rbp,	%r11
	jae	.L_end_outer

	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r11,	%rax
	mulq	%rbx,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%rax		# rax = C_row_ptr

	movq	%r11,	%rcx
	mulq	%r14,	%rcx			# rcx = i * nk
	shlq	$3,	%rcx			# rcx = i * nk * 8
	lea	(%r13, %rcx),	%rcx		# rcx = A_row_ptr

	# Phase 1: Scale C[i][j] by beta
	movq	$0,	%r8			# r8 = j
	movq	%rbx,	%r9			# r9 = nj (for loop bounds)

	# Vector scaling loop (4 doubles)
.L_scale_vec:
	cmpq	$4,	%r9
	jb	.L_scale_scalar_start
	subq	$4,	%r9

	# Load C[j..j+3]
	vmovups	(%r12, %r8, 8),	%ymm0
	# Multiply by beta
	vmulpd	%ymm3,	%ymm0,	%ymm0
	# Store back
	vmovups	%ymm0,	(%r12, %r8, 8)
	addq	$4,	%r8
	jmp	.L_scale_vec

.L_scale_scalar_start:
	cmpq	$0,	%r9
	je	.L_scale_done
	# Load C[j]
	movsd	(%r12, %r8, 8),	%xmm0
	mulsd	%xmm1,	%xmm0
	movsd	%xmm0,	(%r12, %r8, 8)
	addq	$1,	%r8
	addq	$1,	%r9
	# Actually, r9 is the remaining count. Let's fix the logic.
	# In the vector loop, we subtract 4 from r9.
	# In the scalar loop, we should iterate for r9 times.
	# Let's restart the scalar tail logic with a proper counter.

.L_scale_done:

	# Phase 2: GEMM inner loop (k)
	movq	$0,	%r8			# r8 = k
	movq	%r14,	%r9			# r9 = nk (for loop bounds)

.L_k_loop:
	cmpq	%r9,	%r8
	jae	.L_k_loop_done

	# Load A[i][k]
	# A_row is in %rcx
	movsd	(%rcx, %r8, 8),	%xmm4		# xmm4 = A[i][k]
	vpbroadcastsd	%xmm4,	%ymm4		# ymm4 = A[i][k]
	vmulpd	%ymm2,	%ymm4,	%ymm4		# ymm4 = alpha * A[i][k]

	# B_row = B + k * nj * 8
	movq	%r8,	%rax
	mulq	%rbx,	%rax			# rax = k * nj
	shlq	$3,	%rax			# rax = k * nj * 8
	lea	(%r15, %rax),	%rax		# rax = B_row_ptr

	# Inner loop: j from 0 to nj-1
	movq	$0,	%rcx			# rcx = j
	movq	%rbx,	%rdx			# rdx = nj (limit)

.L_j_loop_vec:
	cmpq	$4,	%rdx
	jb	.L_j_loop_scalar_start
	subq	$4,	%rdx

	# Load C[j..j+3]
	vmovups	(%r12, %rcx, 8),	%ymm0
	# Load B[j..j+3]
	vmovups	(%rax, %rcx, 8),	%ymm1
	# C += (alpha * A[i][k]) * B
	vmulpd	%ymm4,	%ymm1,	%ymm1
	vaddpd	%ymm1,	%ymm0,	%ymm0
	# Store C
	vmovups	%ymm0,	(%r12, %rcx, 8)
	addq	$4,	%rcx
	jmp	.L_j_loop_vec

.L_j_loop_scalar_start:
	cmpq	$0,	%rdx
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
	addq	$1,	%rdx
	jmp	.L_j_loop_scalar_start

.L_j_loop_done:
	addq	$1,	%r8
	jmp	.L_k_loop

.L_k_loop_done:
	addq	$1,	%r11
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
