	.text
	.globl mm3
	.p2align 4
	.code64

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G

mm3:
	# Prologue
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save arguments to callee-saved and other registers
	movq	%rdi, %rbx     # rbx = ni
	movq	%rsi, %r12     # r12 = nj
	movq	%rdx, %r13     # r13 = nk
	movq	%rcx, %r14     # r14 = nl
	movq	%r8,  %r15     # r15 = nm
	movq	%r9,  %r10     # r10 = E

	# Load pointers from stack (after 8 pushes, original rsp is at rsp+64)
	# A is at [original_rsp+0] = [rsp+64]
	# B is at [original_rsp+8] = [rsp+72]
	# F is at [original_rsp+16] = [rsp+80]
	# C is at [original_rsp+24] = [rsp+88]
	# D is at [original_rsp+32] = [rsp+96]
	# G is at [original_rsp+40] = [rsp+104]

	movq	[rsp+64], %r11    # r11 = A
	movq	[rsp+72], %rbp    # rbp = B
	movq	[rsp+80], %rax    # rax = F (volatile, but we'll reload when needed)
	movq	[rsp+88], %rcx    # rcx = C
	movq	[rsp+96], %rsi    # rsi = D
	movq	[rsp+104], %rdx   # rdx = G

	# Register map:
	# rbx = ni
	# r12 = nj
	# r13 = nk
	# r14 = nl
	# r15 = nm
	# r10 = E
	# r11 = A
	# rbp = B
	# rax = F
	# rcx = C
	# rsi = D
	# rdx = G

	# =================================================================
	# Part 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	#
	# Strategy: for each i, for each j, compute inner product over k.
	# We'll process j in blocks of 8 for AVX2.

	movq	$0, %rax          # i = 0
.L1_i:
	cmpq	%rbx, %rax
	je	.L1_i_end

	movq	$0, %rcx         # j = 0
.L1_j:
	cmpq	%r12, %rcx
	jge	.L1_j_end

	# Check if we can process 8 columns at once
	movq	%r12, %r8
	subq	%rcx, %r8
	cmpq	$8, %r8
	jl	.L1_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0

	movq	$0, %rdx         # k = 0
.L1_k:
	cmpq	%r13, %rdx
	je	.L1_k_end

	# Load A[i,k] and broadcast
	movq	%rax, %r8
	imulq	%r13, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%r11, %r8
	movsd	(%r8), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load B[k, j..j+7]
	# B[k,j] = B + k*nj + j
	movq	%rdx, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	addq	%rbp, %r8
	vmovapd	%ymm2, (%r8)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rdx
	jmp	.L1_k

.L1_k_end:
	# Store E[i, j..j+7]
	# E[i,j] = E + i*nj + j
	movq	%rax, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	addq	%r10, %r8
	vmovapd	%ymm0, (%r8)

	addq	$8, %rcx
	jmp	.L1_j

.L1_j_tail:
	# Scalar tail for remaining j columns
	movq	%rcx, %rdx       # j index
.L1_j_tail_loop:
	cmpq	%r12, %rdx
	jge	.L1_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r8          # k = 0
.L1_j_tail_k:
	cmpq	%r13, %r8
	je	.L1_j_tail_k_end

	# A[i,k]
	movq	%rax, %r9
	imulq	%r13, %r9
	addq	%r8, %r9
	shlq	$3, %r9
	addq	%r11, %r9
	movsd	(%r9), %xmm1

	# B[k,j]
	movq	%r8, %r9
	imulq	%r12, %r9
	addq	%rdx, %r9
	shlq	$3, %r9
	addq	%rbp, %r9
	movsd	(%r9), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r8
	jmp	.L1_j_tail_k

.L1_j_tail_k_end:
	# Store E[i,j]
	movq	%rax, %r8
	imulq	%r12, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%r10, %r8
	movsd	%xmm0, (%r8)

	incq	%rdx
	jmp	.L1_j_tail_loop

.L1_j_end:
	incq	%rax
	jmp	.L1_i

.L1_i_end:

	# =================================================================
	# Part 2: F = C * D
	# F[i,j] = sum_{k=0}^{nm-1} C[i,k] * D[k,j]
	# C is nj x nm, D is nm x nl, F is nj x nl

	movq	$0, %rax          # i = 0
.L2_i:
	cmpq	%r12, %rax
	je	.L2_i_end

	movq	$0, %rcx         # j = 0
.L2_j:
	cmpq	%r14, %rcx
	jge	.L2_j_end

	movq	%r14, %r8
	subq	%rcx, %r8
	cmpq	$8, %r8
	jl	.L2_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0

	movq	$0, %rdx         # k = 0
.L2_k:
	cmpq	%r15, %rdx
	je	.L2_k_end

	# Load C[i,k] and broadcast
	movq	%rax, %r8
	imulq	%r15, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%rcx, %r8   # Oops, rcx is C pointer! Need to use different register
	# Let me fix: C pointer is in rcx, but we're using rcx for j. Need to reload C.
	# Actually, I made an error: C is in rcx, but rcx is also used for j loop.
	# Let me restructure: save C to a different register.

	# I need to fix this. Let me use r11 for C temporarily since A is no longer needed in Part 2.
	# But r11 = A from Part 1. A is not needed in Part 2.
	# Let's reload C from stack.
	# C is at [rsp+88]
	movq	[rsp+88], %r9    # r9 = C
	movq	%rax, %r8
	imulq	%r15, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%r9, %r8
	movsd	(%r8), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load D[k, j..j+7]
	# D[k,j] = D + k*nl + j
	movq	%rdx, %r8
	imulq	%r14, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	addq	%rsi, %r8
	vmovapd	%ymm2, (%r8)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rdx
	jmp	.L2_k

.L2_k_end:
	# Store F[i, j..j+7]
	# F[i,j] = F + i*nl + j
	# F is at [rsp+80]
	movq	%rax, %r8
	imulq	%r14, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	movq	[rsp+80], %r9    # r9 = F
	addq	%r8, %r9
	vmovapd	%ymm0, (%r9)

	addq	$8, %rcx
	jmp	.L2_j

.L2_j_tail:
	movq	%rcx, %rdx       # j index
.L2_j_tail_loop:
	cmpq	%r14, %rdx
	jge	.L2_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r8          # k = 0
.L2_j_tail_k:
	cmpq	%r15, %r8
	je	.L2_j_tail_k_end

	# C[i,k]
	movq	[rsp+88], %r9    # C
	movq	%rax, %r10
	imulq	%r15, %r10
	addq	%r8, %r10
	shlq	$3, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm1

	# D[k,j]
	movq	%r8, %r10
	imulq	%r14, %r10
	addq	%rdx, %r10
	shlq	$3, %r10
	addq	%rsi, %r10
	movsd	(%r10), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r8
	jmp	.L2_j_tail_k

.L2_j_tail_k_end:
	# Store F[i,j]
	movq	%rax, %r8
	imulq	%r14, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	movq	[rsp+80], %r9    # F
	addq	%r8, %r9
	movsd	%xmm0, (%r9)

	incq	%rdx
	jmp	.L2_j_tail_loop

.L2_j_end:
	incq	%rax
	jmp	.L2_i

.L2_i_end:

	# =================================================================
	# Part 3: G = E * F
	# G[i,j] = sum_{k=0}^{nj-1} E[i,k] * F[k,j]
	# E is ni x nj, F is nj x nl, G is ni x nl

	movq	$0, %rax          # i = 0
.L3_i:
	cmpq	%rbx, %rax
	je	.L3_i_end

	movq	$0, %rcx         # j = 0
.L3_j:
	cmpq	%r14, %rcx
	jge	.L3_j_end

	movq	%r14, %r8
	subq	%rcx, %r8
	cmpq	$8, %r8
	jl	.L3_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0

	movq	$0, %rdx         # k = 0
.L3_k:
	cmpq	%r12, %rdx
	je	.L3_k_end

	# Load E[i,k] and broadcast
	# E is at r10
	movq	%rax, %r8
	imulq	%r12, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	addq	%r10, %r8
	movsd	(%r8), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load F[k, j..j+7]
	# F is at [rsp+80]
	movq	%rdx, %r8
	imulq	%r14, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	movq	[rsp+80], %r9    # r9 = F
	addq	%r8, %r9
	vmovapd	%ymm2, (%r9)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rdx
	jmp	.L3_k

.L3_k_end:
	# Store G[i, j..j+7]
	# G is at rdx (from prologue), but we've clobbered rdx. Reload.
	# G is at [rsp+104]
	movq	%rax, %r8
	imulq	%r14, %r8
	addq	%rcx, %r8
	shlq	$3, %r8
	movq	[rsp+104], %r9   # r9 = G
	addq	%r8, %r9
	vmovapd	%ymm0, (%r9)

	addq	$8, %rcx
	jmp	.L3_j

.L3_j_tail:
	movq	%rcx, %rdx       # j index
.L3_j_tail_loop:
	cmpq	%r14, %rdx
	jge	.L3_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r8          # k = 0
.L3_j_tail_k:
	cmpq	%r12, %r8
	je	.L3_j_tail_k_end

	# E[i,k]
	movq	%rax, %r9
	imulq	%r12, %r9
	addq	%r8, %r9
	shlq	$3, %r9
	addq	%r10, %r9
	movsd	(%r9), %xmm1

	# F[k,j]
	movq	%r8, %r9
	imulq	%r14, %r9
	addq	%rdx, %r9
	shlq	$3, %r9
	movq	[rsp+80], %r10   # r10 = F
	addq	%r9, %r10
	movsd	(%r10), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r8
	jmp	.L3_j_tail_k

.L3_j_tail_k_end:
	# Store G[i,j]
	movq	%rax, %r8
	imulq	%r14, %r8
	addq	%rdx, %r8
	shlq	$3, %r8
	movq	[rsp+104], %r9   # r9 = G
	addq	%r8, %r9
	movsd	%xmm0, (%r9)

	incq	%rdx
	jmp	.L3_j_tail_loop

.L3_j_end:
	incq	%rax
	jmp	.L3_i

.L3_i_end:

	# Epilogue
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
