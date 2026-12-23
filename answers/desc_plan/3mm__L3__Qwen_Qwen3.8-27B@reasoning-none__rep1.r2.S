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
#
# Strategy:
#   1. E = A * B   (ni x nj)
#   2. F = C * D   (nj x nl)
#   3. G = E * F   (ni x nl)
#
# Loop order for each multiplication (e.g., X = A * B):
#   For i in 0..rows_A-1:
#     For j_block in 0..cols_B-1 step 8:
#       If cols_B - j_block >= 8:
#         Vectorized AVX2 inner loop over k
#       Else:
#         Scalar inner loop for remaining columns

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

	# Save arguments
	movq	%rdi, %rbx     # rbx = ni
	movq	%rsi, %r12     # r12 = nj
	movq	%rdx, %r13     # r13 = nk
	movq	%rcx, %r14     # r14 = nl
	movq	%r8,  %r15     # r15 = nm
	movq	%r9,  %r10     # r10 = E

	# Load pointers from stack
	# Original RSP was at RSP-16 due to 8 pushes? No.
	# Let's count: 8 pushes = 64 bytes.
	# So original [rsp+8] is now [rsp+8+64] = [rsp+72]
	# Let's verify.
	# Entry: RSP points to first stack arg (A)? No.
	# At function entry, RSP points to the first argument on stack (A).
	# After 8 pushes, RSP is 64 bytes lower.
	# So A is at [rsp+64+8]? No.
	# At entry:
	#   [rsp+0] = A (arg 7)
	#   [rsp+8] = B (arg 8)
	#   ...
	#   [rsp+48] = G (arg 12)
	#
	# After 8 pushes:
	#   New RSP = Old RSP - 64
	#   So Old [rsp+0] is at New [rsp+64]
	#   Old [rsp+8] is at New [rsp+72]
	#
	# Let's map:
	#   A is at [rsp+64]
	#   B is at [rsp+72]
	#   F is at [rsp+80]
	#   C is at [rsp+88]
	#   D is at [rsp+96]
	#   G is at [rsp+104]

	movq	[rsp+64], %r11    # r11 = A (temp, will be reused as F in Part 3? No, let's use distinct regs)
	movq	[rsp+72], %rbp    # rbp = B
	movq	[rsp+80], %rax    # rax = F (volatile, use for Part 2/3)
	movq	[rsp+88], %rdi    # rdi = C (overwritten ni? No, ni is in rbx)
	movq	[rsp+96], %rsi    # rsi = D (overwritten nj? No, nj is in r12)
	movq	[rsp+104], %rdx   # rdx = G (overwritten nk? No, nk is in r13)

	# Current Register Map:
	# rbx = ni
	# r12 = nj
	# r13 = nk
	# r14 = nl
	# r15 = nm
	# r10 = E
	# r11 = A
	# rbp = B
	# rax = F
	# rdi = C
	# rsi = D
	# rdx = G

	# =================================================================
	# Part 1: E = A * B
	# ni x nj = (ni x nk) * (nk x nj)
	#
	# Registers:
	#   rbx = ni
	#   r12 = nj
	#   r13 = nk
	#   r10 = E
	#   r11 = A
	#   rbp = B
	#
	# Loop variables:
	#   rax = i
	#   rcx = j_block
	#   rdx = k
	#   r8  = ptr_A_row (A + i*nk*8)
	#   r9  = ptr_B_row (B + k*nj*8 + j_block*8) -- updated in loop
	#   ymm0 = accumulator

	movq	$0, %rax
.L1_i:
	cmpq	%rbx, %rax
	je	.L1_i_end

	# ptr_A_row = A + i * nk * 8
	movq	%rax, %r8
	imulq	%r13, %r8
	shlq	$3, %r8
	addq	%r11, %r8

	movq	$0, %rcx
.L1_j:
	cmpq	%r12, %rcx
	jge	.L1_j_end

	# Check if we have at least 8 columns
	movq	%r12, %r9
	subq	%rcx, %r9
	cmpq	$8, %r9
	jl	.L1_j_tail

	vxorpd	%ymm0, %ymm0

	movq	$0, %rdx
.L1_k:
	cmpq	%r13, %rdx
	je	.L1_k_end

	# Load A[i, k]
	movsd	(%r8, %rdx, 8), %xmm1
	vmovddup	%ymm1, %xmm1

	# Compute address of B[k, j_block..j_block+7]
	# B is nk x nj.
	# B[k, j] = B + k*nj + j.
	# Addr = B + k*nj*8 + j_block*8
	# We can compute this as: B + (k*nj + j_block)*8
	# Or incrementally.
	# Let's compute address using r9 as pointer.
	# r9 = B + j_block*8 initially?
	# No, B changes with k.
	# Let's use:
	# addr = rbp + rdx*r12*8 + rcx*8
	# movq %rdx, %r9
	# imulq %r12, %r9
	# shlq $3, %r9
	# lea (%rbp, %r9), %r9 -- No, we need to add rcx*8.
	# Let's do:
	# movq %rdx, %r9
	# imulq %r12, %r9
	# addq %rcx, %r9
	# shlq $3, %r9
	# addq %rbp, %r9

	movq	%rdx, %r9
	imulq	%r12, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	%rbp, %r9

	vmovapd	%ymm2, (%r9)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rdx
	jmp	.L1_k

.L1_k_end:
	# Store to E[i, j_block..j_block+7]
	# E is ni x nj.
	# E[i, j] = E + i*nj + j.
	# Addr = E + (i*nj + j_block)*8
	movq	%rax, %r9
	imulq	%r12, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	%r10, %r9
	vmovapd	%ymm0, (%r9)

	addq	$8, %rcx
	jmp	.L1_j

.L1_j_tail:
	# Scalar tail for j
	movq	%rcx, %rdx	# d = j index
.L1_j_tail_loop:
	cmpq	%r12, %rdx
	jge	.L1_j_end

	movsd	$0.0, %xmm0
	movq	$0, %r8	# k loop
.L1_j_tail_k:
	cmpq	%r13, %r8
	je	.L1_j_tail_k_end

	# A[i, k]
	movsd	(%r11, %rax, 8*0), %xmm1 # Wrong address calculation
	# A[i, k] = A + i*nk + k
	# We need to compute this address.
	# Let's reuse registers.
	# r8 is k.
	# We need A + (rax*r13 + r8)*8
	movq	%rax, %r9
	imulq	%r13, %r9
	addq	%r8, %r9
	shlq	$3, %r9
	addq	%r11, %r9
	movsd	(%r9), %xmm1

	# B[k, j]
	# B + (r8*r12 + rdx)*8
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
	# Store E[i, j]
	# E + (rax*r12 + rdx)*8
	movq	%rax, %r9
	imulq	%r12, %r9
	addq	%rdx, %r9
	shlq	$3, %r9
	addq	%r10, %r9
	movsd	%xmm0, (%r9)

	incq	%rdx
	jmp	.L1_j_tail_loop

.L1_j_end:
	incq	%rax
	jmp	.L1_i

.L1_i_end:

	# =================================================================
	# Part 2: F = C * D
	# nj x nl = (nj x nm) * (nm x nl)
	#
	# Registers:
	#   r12 = nj
	#   r14 = nl
	#   r15 = nm
	#   rax = F
	#   rdi = C
	#   rsi = D
	#
	# Loop variables:
	#   rax is F, so use rbx? No, rbx is ni.
	#   We can reuse volatile regs.
	#   Let's use:
	#   r8 = i (row of C)
	#   r9 = j_block
	#   rcx = k

	movq	$0, %r8
.L2_i:
	cmpq	%r12, %r8
	je	.L2_i_end

	# ptr_C_row = C + i * nm * 8
	movq	%r8, %r10
	imulq	%r15, %r10
	shlq	$3, %r10
	addq	%rdi, %r10

	movq	$0, %r9
.L2_j:
	cmpq	%r14, %r9
	jge	.L2_j_end

	movq	%r14, %rax
	subq	%r9, %rax
	cmpq	$8, %rax
	jl	.L2_j_tail

	vxorpd	%ymm0, %ymm0

	movq	$0, %rcx
.L2_k:
	cmpq	%r15, %rcx
	je	.L2_k_end

	# C[i, k]
	movsd	(%r10, %rcx, 8), %xmm1
	vmovddup	%ymm1, %xmm1

	# D[k, j_block..j_block+7]
	# D is nm x nl.
	# D[k, j] = D + k*nl + j.
	# Addr = D + (k*nl + j_block)*8
	movq	%rcx, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rsi, %rax
	vmovapd	%ymm2, (%rax)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rcx
	jmp	.L2_k

.L2_k_end:
	# Store to F[i, j_block..j_block+7]
	# F is nj x nl.
	# F[i, j] = F + i*nl + j.
	# Addr = F + (i*nl + j_block)*8
	movq	%r8, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rax, %rax # Wait, rax is offset. F is in...?
	# We overwrote F pointer. Let's reload or save F in a saved reg.
	# We used rax for F initially, but clobbered it.
	# Let's reload F from stack.
	# F is at [rsp+80]
	movq	[rsp+80], %r11 # Reuse r11 for F
	addq	%rax, %r11
	vmovapd	%ymm0, (%r11)

	addq	$8, %r9
	jmp	.L2_j

.L2_j_tail:
	movq	%r9, %rdx
.L2_j_tail_loop:
	cmpq	%r14, %rdx
	jge	.L2_j_end

	movsd	$0.0, %xmm0
	movq	$0, %r8 # k loop
.L2_j_tail_k:
	cmpq	%r15, %r8
	je	.L2_j_tail_k_end

	# C[i, k]
	# i is in... we used r8 for i, but now r8 is k.
	# We need i. Let's save i in rbx? No, rbx is ni.
	# We can save i in r10? r10 is ptr_C_row.
	# Let's re-map.
	# We need i (row of C) and k (inner).
	# Let's use rcx for k and r8 for i? But r8 was i.
	# In .L2_j_tail, we changed r8 to k.
	# We lost i.
	# Let's fix register usage in Part 2.
	#
	# Revised Part 2 Registers:
	#   rbx = ni (unused here)
	#   r12 = nj
	#   r13 = nk (unused)
	#   r14 = nl
	#   r15 = nm
	#   r10 = E (unused)
	#   r11 = A (unused)
	#   rbp = B (unused)
	#   rax = F (pointer)
	#   rdi = C
	#   rsi = D
	#
	# Loop:
	#   i (row of C): use r9? No, let's use rcx for i.
	#   j_block: use r8.
	#   k: use r10.

	# Restart Part 2 with better reg usage

.L2_i_restart:
	movq	$0, %rcx		# i = 0
.L2_i2:
	cmpq	%r12, %rcx
	je	.L2_i_end

	# ptr_C_row = C + i * nm * 8
	movq	%rcx, %r8
	imulq	%r15, %r8
	shlq	$3, %r8
	addq	%rdi, %r8

	movq	$0, %r9		# j_block = 0
.L2_j2:
	cmpq	%r14, %r9
	jge	.L2_j_end

	movq	%r14, %rax
	subq	%r9, %rax
	cmpq	$8, %rax
	jl	.L2_j_tail2

	vxorpd	%ymm0, %ymm0

	movq	$0, %r10		# k = 0
.L2_k2:
	cmpq	%r15, %r10
	je	.L2_k_end2

	# C[i, k]
	movsd	(%r8, %r10, 8), %xmm1
	vmovddup	%ymm1, %xmm1

	# D[k, j_block..j_block+7]
	# D + (k*nl + j_block)*8
	movq	%r10, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rsi, %rax
	vmovapd	%ymm2, (%rax)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r10
	jmp	.L2_k2

.L2_k_end2:
	# Store to F[i, j_block..j_block+7]
	# F + (i*nl + j_block)*8
	movq	%rcx, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rax, %rax # Offset
	movq	[rsp+80], %r11 # F pointer
	addq	%rax, %r11
	vmovapd	%ymm0, (%r11)

	addq	$8, %r9
	jmp	.L2_j2

.L2_j_tail2:
	movq	%r9, %rdx		# j index
.L2_j_tail_loop2:
	cmpq	%r14, %rdx
	jge	.L2_j_end

	movsd	$0.0, %xmm0
	movq	$0, %r10		# k = 0
.L2_j_tail_k2:
	cmpq	%r15, %r10
	je	.L2_j_tail_k_end2

	# C[i, k]
	# i is in rcx
	movq	%rcx, %rax
	imulq	%r15, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rdi, %rax
	movsd	(%rax), %xmm1

	# D[k, j]
	# D + (k*nl + j)*8
	movq	%r10, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%rsi, %rax
	movsd	(%rax), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r10
	jmp	.L2_j_tail_k2

.L2_j_tail_k_end2:
	# Store F[i, j]
	# F + (i*nl + j)*8
	movq	%rcx, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	movq	[rsp+80], %r11 # F
	addq	%rax, %r11
	movsd	%xmm0, (%r11)

	incq	%rdx
	jmp	.L2_j_tail_loop2

.L2_j_end:
	incq	%rcx
	jmp	.L2_i2

.L2_i_end:

	# =================================================================
	# Part 3: G = E * F
	# ni x nl = (ni x nj) * (nj x nl)
	#
	# Registers:
	#   rbx = ni
	#   r12 = nj
	#   r14 = nl
	#   r10 = E
	#   r11 = F (from Part 2)
	#   rdx = G
	#
	# Loop:
	#   i (row of E): rcx
	#   j_block: r9
	#   k: r8

	movq	$0, %rcx		# i = 0
.L3_i:
	cmpq	%rbx, %rcx
	je	.L3_i_end

	movq	$0, %r9		# j_block = 0
.L3_j:
	cmpq	%r14, %r9
	jge	.L3_j_end

	movq	%r14, %rax
	subq	%r9, %rax
	cmpq	$8, %rax
	jl	.L3_j_tail

	vxorpd	%ymm0, %ymm0

	movq	$0, %r8		# k = 0
.L3_k:
	cmpq	%r12, %r8
	je	.L3_k_end

	# E[i, k]
	# E + (i*nj + k)*8
	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	movsd	(%rax), %xmm1
	vmovddup	%ymm1, %xmm1

	# F[k, j_block..j_block+7]
	# F + (k*nl + j_block)*8
	movq	%r8, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	vmovapd	%ymm2, (%rax)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r8
	jmp	.L3_k

.L3_k_end:
	# Store to G[i, j_block..j_block+7]
	# G + (i*nl + j_block)*8
	movq	%rcx, %rax
	imulq	%r14, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	vmovapd	%ymm0, (%rax)

	addq	$8, %r9
	jmp	.L3_j

.L3_j_tail:
	movq	%r9, %rdx		# j index
.L3_j_tail_loop:
	cmpq	%r14, %rdx
	jge	.L3_j_end

	movsd	$0.0, %xmm0
	movq	$0, %r8		# k = 0
.L3_j_tail_k:
	cmpq	%r12, %r8
	je	.L3_j_tail_k_end

	# E[i, k]
	movq	%rcx, %rax
	imulq	%r12, %rax
	addq	%r8, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	movsd	(%rax), %xmm1

	# F[k, j]
	movq	%r8, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	(%rax), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r8
	jmp	.L3_j_tail_k

.L3_j_tail_k_end:
	# Store G[i, j]
	# G + (i*nl + j)*8
	movq	%rcx, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	movsd	%xmm0, (%rax)

	incq	%rdx
	jmp	.L3_j_tail_loop

.L3_j_end:
	incq	%rcx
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
