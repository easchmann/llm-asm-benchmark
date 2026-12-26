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

	# Save arguments to callee-saved registers
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	movq	%r8,  %r15     # r15 = nm
	movq	%r9,  %r14     # r14 = E
	movq	%rcx, %r13     # r13 = nl
	movq	%rdx, %r12     # r12 = nk
	movq	%rsi, %r12     # Wait, r12 is already used. Let me re-plan registers.
	# Let's use:
	# rbx = ni
	# rbp = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# r15 = E
	# And we need pointers to A, B, C, D, F, G
	# We can load them from stack into volatile registers as needed, or save more.
	# We have rbx, rbp, r12, r13, r14, r15 saved. That's 6 registers.
	# Arguments: ni, nj, nk, nl, nm (5 scalars) + E, A, B, F, C, D, G (7 pointers)
	# Total 12 values. We have 6 callee-saved. We need 6 more.
	# We can use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 (volatile).
	# Let's map:
	# rbx = ni
	# rbp = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# r15 = E
	# rax = A (load from stack)
	# rcx = B (load from stack)
	# rdx = F (load from stack)
	# rsi = C (load from stack)
	# rdi = D (load from stack)
	# r8  = G (load from stack)
	# This works. A, B, F, C, D, G are in volatile registers.

	movq	%rdi, %rbx     # rbx = ni
	movq	%rsi, %rbp     # rbp = nj
	movq	%rdx, %r12     # r12 = nk
	movq	%rcx, %r13     # r13 = nl
	movq	%r8,  %r14     # r14 = nm
	movq	%r9,  %r15     # r15 = E

	# Load pointers from stack
	# Original stack layout at function entry:
	# [rsp]   = return address
	# [rsp+8]  = A
	# [rsp+16] = B
	# [rsp+24] = F
	# [rsp+32] = C
	# [rsp+40] = D
	# [rsp+48] = G
	# After 6 pushes, rsp has decreased by 48.
	# So original [rsp] is now at [rsp+48].
	# Original [rsp+8] is now at [rsp+56].
	# Original [rsp+16] is now at [rsp+64].
	# Original [rsp+24] is now at [rsp+72].
	# Original [rsp+32] is now at [rsp+80].
	# Original [rsp+40] is now at [rsp+88].
	# Original [rsp+48] is now at [rsp+96].

	movq	[rsp+56], %rax    # rax = A
	movq	[rsp+64], %rcx    # rcx = B
	movq	[rsp+72], %rdx    # rdx = F
	movq	[rsp+80], %rsi    # rsi = C
	movq	[rsp+88], %rdi    # rdi = D
	movq	[rsp+96], %r8     # r8  = G

	# Register map:
	# rbx = ni
	# rbp = nj
	# r12 = nk
	# r13 = nl
	# r14 = nm
	# r15 = E
	# rax = A
	# rcx = B
	# rdx = F
	# rsi = C
	# rdi = D
	# r8  = G

	# =================================================================
	# Part 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	#
	# Strategy: for each i, for each j, compute inner product over k.
	# We'll process j in blocks of 8 for AVX2.

	movq	$0, %r9          # i = 0
.L1_i:
	cmpq	%rbx, %r9
	je	.L1_i_end

	movq	$0, %r10         # j = 0
.L1_j:
	cmpq	%rbp, %r10
	jge	.L1_j_end

	# Check if we can process 8 columns at once
	movq	%rbp, %r11
	subq	%r10, %r11
	cmpq	$8, %r11
	jl	.L1_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	$0, %r11        # k = 0
.L1_k:
	cmpq	%r12, %r11
	je	.L1_k_end

	# Load A[i,k] and broadcast
	movq	%r9, %r11
	imulq	%r12, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%rax, %r11
	movsd	(%r11), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load B[k, j..j+7]
	# B[k,j] = B + k*nj + j
	movq	%r11, %r11
	# Wait, r11 was k. I overwrote it. Let's use r11 for k counter properly.
	# Let's restart the k loop logic with cleaner register usage.
	# We need a register for k. Let's use %r11 for k.
	# But I just overwrote %r11. Let me fix this.

	# Let's use a different approach for the k loop.
	# Actually, let's just fix the code properly.

	# I will rewrite the whole thing more carefully.

.L1_k_restart:
	movq	$0, %r11        # k = 0
.L1_k:
	cmpq	%r12, %r11
	je	.L1_k_end

	# Load A[i,k] and broadcast
	# A[i,k] = A + i*nk + k
	movq	%r9, %r11
	imulq	%r12, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%rax, %r11
	movsd	(%r11), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load B[k, j..j+7]
	# B[k,j] = B + k*nj + j
	movq	%r11, %r11
	imulq	%rbp, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rcx, %r11
	vmovapd	%ymm2, (%r11)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r11
	jmp	.L1_k

.L1_k_end:
	# Store E[i, j..j+7]
	# E[i,j] = E + i*nj + j
	movq	%r9, %r11
	imulq	%rbp, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%r15, %r11
	vmovapd	%ymm0, (%r11)

	addq	$8, %r10
	jmp	.L1_j

.L1_j_tail:
	# Scalar tail for remaining j columns
	movq	%r10, %r11       # j index
.L1_j_tail_loop:
	cmpq	%rbp, %r11
	jge	.L1_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r11          # k = 0
.L1_j_tail_k:
	cmpq	%r12, %r11
	je	.L1_j_tail_k_end

	# A[i,k]
	movq	%r9, %r11
	imulq	%r12, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%rax, %r11
	movsd	(%r11), %xmm1

	# B[k,j]
	movq	%r11, %r11
	imulq	%rbp, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rcx, %r11
	movsd	(%r11), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L1_j_tail_k

.L1_j_tail_k_end:
	# Store E[i,j]
	movq	%r9, %r11
	imulq	%rbp, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%r15, %r11
	movsd	%xmm0, (%r11)

	incq	%r10
	jmp	.L1_j_tail_loop

.L1_j_end:
	incq	%r9
	jmp	.L1_i

.L1_i_end:

	# =================================================================
	# Part 2: F = C * D
	# F[i,j] = sum_{k=0}^{nm-1} C[i,k] * D[k,j]
	# C is nj x nm, D is nm x nl, F is nj x nl

	movq	$0, %r9          # i = 0
.L2_i:
	cmpq	%rbp, %r9
	je	.L2_i_end

	movq	$0, %r10         # j = 0
.L2_j:
	cmpq	%r13, %r10
	jge	.L2_j_end

	movq	%r13, %r11
	subq	%r10, %r11
	cmpq	$8, %r11
	jl	.L2_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	$0, %r11         # k = 0
.L2_k:
	cmpq	%r14, %r11
	je	.L2_k_end

	# Load C[i,k] and broadcast
	# C[i,k] = C + i*nm + k
	movq	%r9, %r11
	imulq	%r14, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%rsi, %r11
	movsd	(%r11), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load D[k, j..j+7]
	# D[k,j] = D + k*nl + j
	movq	%r11, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdi, %r11
	vmovapd	%ymm2, (%r11)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r11
	jmp	.L2_k

.L2_k_end:
	# Store F[i, j..j+7]
	# F[i,j] = F + i*nl + j
	movq	%r9, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdx, %r11
	vmovapd	%ymm0, (%r11)

	addq	$8, %r10
	jmp	.L2_j

.L2_j_tail:
	movq	%r10, %r11       # j index
.L2_j_tail_loop:
	cmpq	%r13, %r11
	jge	.L2_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r11          # k = 0
.L2_j_tail_k:
	cmpq	%r14, %r11
	je	.L2_j_tail_k_end

	# C[i,k]
	movq	%r9, %r11
	imulq	%r14, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%rsi, %r11
	movsd	(%r11), %xmm1

	# D[k,j]
	movq	%r11, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdi, %r11
	movsd	(%r11), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L2_j_tail_k

.L2_j_tail_k_end:
	# Store F[i,j]
	movq	%r9, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdx, %r11
	movsd	%xmm0, (%r11)

	incq	%r10
	jmp	.L2_j_tail_loop

.L2_j_end:
	incq	%r9
	jmp	.L2_i

.L2_i_end:

	# =================================================================
	# Part 3: G = E * F
	# G[i,j] = sum_{k=0}^{nj-1} E[i,k] * F[k,j]
	# E is ni x nj, F is nj x nl, G is ni x nl

	movq	$0, %r9          # i = 0
.L3_i:
	cmpq	%rbx, %r9
	je	.L3_i_end

	movq	$0, %r10         # j = 0
.L3_j:
	cmpq	%r13, %r10
	jge	.L3_j_end

	movq	%r13, %r11
	subq	%r10, %r11
	cmpq	$8, %r11
	jl	.L3_j_tail

	# AVX2 block: 8 columns
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	$0, %r11         # k = 0
.L3_k:
	cmpq	%rbp, %r11
	je	.L3_k_end

	# Load E[i,k] and broadcast
	# E[i,k] = E + i*nj + k
	movq	%r9, %r11
	imulq	%rbp, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%r15, %r11
	movsd	(%r11), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load F[k, j..j+7]
	# F[k,j] = F + k*nl + j
	movq	%r11, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdx, %r11
	vmovapd	%ymm2, (%r11)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r11
	jmp	.L3_k

.L3_k_end:
	# Store G[i, j..j+7]
	# G[i,j] = G + i*nl + j
	movq	%r9, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%r8, %r11
	vmovapd	%ymm0, (%r11)

	addq	$8, %r10
	jmp	.L3_j

.L3_j_tail:
	movq	%r10, %r11       # j index
.L3_j_tail_loop:
	cmpq	%r13, %r11
	jge	.L3_j_end

	movsd	$0x0, %xmm0     # accumulator = 0.0
	movq	$0, %r11          # k = 0
.L3_j_tail_k:
	cmpq	%rbp, %r11
	je	.L3_j_tail_k_end

	# E[i,k]
	movq	%r9, %r11
	imulq	%rbp, %r11
	addq	%r11, %r11
	shlq	$3, %r11
	addq	%r15, %r11
	movsd	(%r11), %xmm1

	# F[k,j]
	movq	%r11, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%rdx, %r11
	movsd	(%r11), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L3_j_tail_k

.L3_j_tail_k_end:
	# Store G[i,j]
	movq	%r9, %r11
	imulq	%r13, %r11
	addq	%r10, %r11
	shlq	$3, %r11
	addq	%r8, %r11
	movsd	%xmm0, (%r11)

	incq	%r10
	jmp	.L3_j_tail_loop

.L3_j_end:
	incq	%r9
	jmp	.L3_i

.L3_i_end:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
