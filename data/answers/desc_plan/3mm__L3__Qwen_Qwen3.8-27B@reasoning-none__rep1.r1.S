	.text
	.globl mm3
	.p2align 4

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Calling convention (System V AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+0]  = A
#   [rsp+8]  = B
#   [rsp+16] = F
#   [rsp+24] = C
#   [rsp+32] = D
#   [rsp+40] = G
#
# Strategy:
#   E = A * B   (ni x nj)
#   F = C * D   (nj x nl)
#   G = E * F   (ni x nl)
#
# For each multiplication C = A * B (using temporary names for the three products),
# we use the loop order: i (row of A), j_block (8 columns of B), k (inner dimension).
# Vectorize across j (8 doubles per YMM).
#   acc (ymm) holds the partial sums for E[i, j_block .. j_block+7].
#   For each k:
#     load A[i, k] (scalar)
#     load B[k, j_block .. j_block+7] (ymm)
#     acc += A[i,k] * B_vec
#
# Tail (nj % 8) handled with scalar doubles.

mm3:
	# Prologue
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save nl in a callee-saved register (rcx will be clobbered by loop counters)
	movq	%rcx, %r11

	# Load stack arguments
	# After 6 pushes, original [rsp] is now at [rsp+48]
	movq	[rsp+48], %rbx     # A
	movq	[rsp+56], %r12     # B
	movq	[rsp+64], %r14     # F
	movq	[rsp+72], %r13     # C
	movq	[rsp+80], %r15     # D
	movq	[rsp+88], %rax     # G
	movq	%r9, %r10          # E (use r10 as E pointer for Part 1 and 3)

	# Current register map:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# r11 = nl
	# r8  = nm
	# r10 = E
	# rbx = A
	# r12 = B
	# r13 = C
	# r14 = F
	# r15 = D
	# rax = G
	#
	# Volatile available: r9, r10(used), r11(used), rax(used), rcx, rdx, rsi, rdi, r8
	# Let's use:
	# r9  = loop counter / temp
	# rax = loop counter / temp
	# rcx = loop counter
	# We need strides:
	# stride_A = nk * 8
	# stride_B = nj * 8
	# stride_C = nm * 8
	# stride_D = nl * 8
	# stride_E = nj * 8
	# stride_F = nl * 8
	#
	# We'll compute strides on the fly using shifts where possible, or store in registers.
	# Since we have limited registers, we'll use r10, r11 for some, but r10 is E, r11 is nl.
	# Let's use r9 and rax for pointers/temps, and compute addresses with lea or imul.
	# Actually, we can use r10 and r11 for strides in the loops, but we need to restore them.
	# Better: use r10 and r11 as general purpose for loops, and reload E/F/G pointers from stack or saved regs.
	# Let's save E, F, G pointers in r10, r14, rax respectively.
	# We will use r9, r11, rax, rcx for loop counters and temps.
	# r11 holds nl, which we need. So let's keep nl in r11.
	# We can use r9, rax, rcx, rdx (nk), rsi (nj), rdi (ni), r8 (nm).
	# Strides:
	# stride_A = rdx * 8
	# stride_B = rsi * 8
	# We can precompute these in r10 and r11? No, r11 is nl.
	# Let's use r10 for stride_A and r11 for stride_B in Part 1, then restore.
	# But r10 is E. We can just reload E from r10 if we save it.
	# Let's just compute addresses using multiplication by 8 (shift left 3) and the loop indices.
	# For a row i of A (ni x nk), A[i, k] is at A + i*nk*8 + k*8.
	# For a column j of B (nk x nj), B[k, j] is at B + k*nj*8 + j*8.
	# We can use:
	# movq  %rdx, %r9; imulq $8, %r9  # r9 = nk*8
	# movq  %rsi, %r10; imulq $8, %r10 # r10 = nj*8 (temporarily overwrite E)
	# We'll save E in r12? No, r12 is B.
	# Let's just use r10 and r11 as temps for strides, and reload E from r9? No.
	# OK, let's just use r10 and r11 for strides, and remember that r10 was E.
	# We'll reload E when needed.
	# Actually, we can keep E in r10 and use r11 for stride_B, and compute stride_A = rdx*8 on the fly.
	# Let's do that.

	# =================================================================
	# Part 1: E = A * B
	# ni x nj = (ni x nk) * (nk x nj)
	# Loop i (0 to ni-1)
	#   Loop j_block (0 to nj-8 step 8)
	#     acc = 0
	#     Loop k (0 to nk-1)
	#       a = A[i, k]
	#       b_vec = B[k, j_block..j_block+7]
	#       acc += a * b_vec
	#     E[i, j_block..j_block+7] = acc
	#   Handle tail j (nj % 8) with scalar
	# =================================================================

	movq	%rsi, %r10		# r10 = nj (temp for stride_B)
	imulq	$8, %r10		# r10 = stride_B = nj*8

	movq	$0, %rax		# i = 0
.L1_i:
	cmpq	%rdi, %rax
	je	.L1_i_end

	# ptr_A_row = A + i * nk * 8
	# Compute i * nk * 8
	movq	%rax, %r9
	imulq	%rdx, %r9		# r9 = i * nk
	shlq	$3, %r9		# r9 = i * nk * 8
	addq	%rbx, %r9		# r9 = ptr_A_row

	movq	$0, %r11		# j_block = 0
.L1_j:
	cmpq	%rsi, %r11
	jge	.L1_j_end		# if j_block >= nj, done

	# Check if we have 8 columns left
	movq	%rsi, %r10		# r10 = nj
	subq	%r11, %r10		# r10 = nj - j_block
	cmpq	$8, %r10
	jl	.L1_j_tail		# if less than 8, go to tail

	vxorpd	%ymm0, %ymm0		# acc = 0

	# ptr_B = B + j_block * 8
	movq	%r11, %r10
	shlq	$3, %r10		# r10 = j_block * 8
	addq	%r12, %r10		# r10 = ptr_B

	movq	$0, %rcx		# k = 0
.L1_k:
	cmpq	%rdx, %rcx
	je	.L1_k_end

	# Load A[i, k] = *(ptr_A_row + k*8)
	movsd	(%r9, %rcx, 8), %xmm1

	# Broadcast to ymm
	vmovddup	%ymm1, %xmm1

	# Load B[k, j_block..j_block+7] = *(ptr_B + k * stride_B)
	# ptr_B is in r10, we need to add k * stride_B
	# stride_B = nj * 8 = rsi * 8
	# Let's precompute stride_B in r10? No, r10 is ptr_B.
	# Let's use a different register for stride_B.
	# Let's use r10 for stride_B and compute ptr_B on the fly.
	# Actually, let's just increment ptr_B by stride_B each iteration.
	# But we overwrote stride_B.
	# Let's reload stride_B.
	# movq %rsi, %r10; imulq $8, %r10  # but r10 is ptr_B
	# Let's use r11 for stride_B? No, r11 is j_block.
	# Let's just compute the address: B + (k * nj + j_block) * 8
	# = r12 + (rcx * rsi + r11) * 8
	# We can use:
	# lea (%r12, %rcx, 8), %r10  # No, scale must be 1,2,4,8.
	# Let's just add stride_B to ptr_B each iteration.
	# We need stride_B in a register.
	# Let's save it in r10 and use a different register for ptr_B.
	# Let's use r10 = stride_B, r11 = ptr_B? No, r11 is j_block.
	# Let's use r10 = stride_B, and compute ptr_B = r12 + r11*8 + rcx*r10.
	# This is: B + j_block*8 + k*stride_B.
	# We can use:
	# movq %r11, %r10; shlq $3, %r10; addq %r12, %r10  # r10 = B + j_block*8
	# Then in loop: ptr_B = r10 + rcx * stride_B
	# But we don't have stride_B.
	# Let's just precompute stride_B in r10, and use r11 for j_block, and compute ptr_B base in r12? No.
	# Let's just do:
	# movq %rsi, %r10; imulq $8, %r10  # r10 = stride_B
	# Then in loop, ptr_B = B + (rcx * rsi + r11) * 8
	# We can use:
	# movq %rcx, %r11_temp  # No
	# Let's just use:
	# addq %r10, %r11  # No, r11 is j_block
	# OK, let's use r10 for stride_B, and r11 for j_block.
	# We'll compute ptr_B as: r12 + (rcx * rsi + r11) * 8
	# This requires multiplication.
	# Let's just increment a pointer.
	# ptr_B = r12 + r11*8
	# In loop: ptr_B += stride_B
	# So we need stride_B in a register.
	# Let's use r10 for stride_B, and store ptr_B in r11? No, r11 is j_block.
	# Let's use r10 for stride_B, and r11 for ptr_B.
	# Then j_block must be in another register.
	# Let's use r9 for j_block.
	# r9 was ptr_A_row. Let's recompute ptr_A_row or store it elsewhere.
	# Let's use r9 for ptr_A_row, r10 for stride_B, r11 for ptr_B, r12 for B base.
	# j_block is in ... we need a register for j_block.
	# Let's use rax for i, r9 for j_block, r10 for stride_B, r11 for ptr_B, r12 for B, r13 for C, r14 for F, r15 for D, r10 for E? No.
	# This is getting messy. Let's just compute the address each time.
	# Address of B[k, j] = B + k*nj + j, in bytes: B + (k*nj + j)*8
	# = r12 + (rcx*rsi + r11)*8
	# We can use:
	# movq %rcx, %r10
	# imulq %rsi, %r10
	# addq %r11, %r10
	# shlq $3, %r10
	# addq %r12, %r10
	# vmovapd %ymm2, (%r10)
	# This is 5 instructions per k iteration, which is acceptable.

.L1_k_v2:
	cmpq	%rdx, %rcx
	je	.L1_k_end

	# Load A[i, k]
	movsd	(%r9, %rcx, 8), %xmm1

	# Broadcast
	vmovddup	%ymm1, %xmm1

	# Compute address of B[k, j_block..j_block+7]
	movq	%rcx, %r10
	imulq	%rsi, %r10
	addq	%r11, %r10
	shlq	$3, %r10
	addq	%r12, %r10

	# Load B vector
	vmovapd	%ymm2, (%r10)

	# Multiply and add
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rcx
	jmp	.L1_k_v2

.L1_k_end:
	# Store acc to E[i, j_block..j_block+7]
	# E is ni x nj. E[i, j] is at E + i*nj + j.
	# Address = E + (i*nj + j_block)*8
	movq	%rax, %r10
	imulq	%rsi, %r10
	addq	%r11, %r10
	shlq	$3, %r10
	addq	%r10, %r10		# No, r10 is E pointer. We need to add to E.
	# E is in r10? No, r10 was E. Let's reload E.
	# We overwrote r10. Let's use a different register.
	# Let's just reload E from the stack or keep it in a saved register.
	# Let's keep E in r10 and not clobber it.
	# We used r10 for temp. Let's save E in r12? No, r12 is B.
	# Let's just reload E.
	movq	[rsp+40], %r10	# E
	addq	%r10, %r10		# No, r10 is E. We need E + offset.
	# Let's redo:
	# offset = (i*nj + j_block) * 8
	# addr = E + offset
	movq	%rax, %r10
	imulq	%rsi, %r10
	addq	%r11, %r10
	shlq	$3, %r10
	# Now r10 is offset. E is at [rsp+40].
	addq	[rsp+40], %r10	# r10 = E + offset
	vmovapd	%ymm0, (%r10)

	addq	$8, %r11
	jmp	.L1_j

.L1_j_tail:
	# Handle tail: j_block to nj-1, scalar
	movq	%rsi, %r10		# r10 = nj
	subq	%r11, %r10		# r10 = nj - j_block
	movq	%r11, %r11		# j = j_block
.L1_j_tail_loop:
	cmpq	%rsi, %r11
	jge	.L1_j_end

	# acc = 0
	movsd	$0.0, %xmm0

	movq	$0, %rcx
.L1_j_tail_k:
	cmpq	%rdx, %rcx
	je	.L1_j_tail_k_end

	# Load A[i, k]
	movsd	(%r9, %rcx, 8), %xmm1

	# Load B[k, j]
	movq	%rcx, %r10
	imulq	%rsi, %r10
	addq	%r11, %r10
	shlq	$3, %r10
	addq	%r12, %r10
	movsd	(%r10), %xmm2

	# acc += A * B
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.L1_j_tail_k

.L1_j_tail_k_end:
	# Store E[i, j]
	movq	%rax, %r10
	imulq	%rsi, %r10
	addq	%r11, %r10
	shlq	$3, %r10
	addq	[rsp+40], %r10
	movsd	%xmm0, (%r10)

	addq	$1, %r11
	jmp	.L1_j_tail_loop

.L1_j_end:
	addq	$1, %rax
	jmp	.L1_i

.L1_i_end:

	# =================================================================
	# Part 2: F = C * D
	# nj x nl = (nj x nm) * (nm x nl)
	# Loop i (0 to nj-1)  [row of C]
	#   Loop j_block (0 to nl-8 step 8)
	#     acc = 0
	#     Loop k (0 to nm-1)
	#       c = C[i, k]
	#       d_vec = D[k, j_block..j_block+7]
	#       acc += c * d_vec
	#     F[i, j_block..j_block+7] = acc
	#   Handle tail
	# =================================================================

	movq	%r8, %r10		# r10 = nm (temp for stride)
	# C is nj x nm. D is nm x nl. F is nj x nl.
	# We need nl in r11.
	# Loop i: 0 to nj-1
	movq	$0, %rax		# i = 0
.L2_i:
	cmpq	%rsi, %rax
	je	.L2_i_end

	# ptr_C_row = C + i * nm * 8
	movq	%rax, %r9
	imulq	%r8, %r9
	shlq	$3, %r9
	addq	%r13, %r9		# r9 = ptr_C_row

	movq	$0, %r11		# j_block = 0
.L2_j:
	cmpq	%r11, %r11		# No, compare with nl
	movq	%r11, %r10
	cmpq	%r11, %r10		# No
	# Let's compare r11 with nl (which is in r11? No, r11 is j_block)
	# nl is in r11? No, we saved nl in r11 earlier.
	# Wait, we saved nl in r11. But we're using r11 for j_block.
	# Let's reload nl.
	movq	[rsp+32], %r10	# No, nl is in r11? Let's check.
	# We did movq %rcx, %r11 at the start. So r11 = nl.
	# But we're using r11 as j_block. Let's use r9 for j_block.
	# r9 is ptr_C_row. Let's use r10 for j_block.
	# Let's re-map:
	# rax = i
	# r9 = ptr_C_row
	# r10 = j_block
	# r11 = nl
	# r12 = B (unused)
	# r13 = C
	# r14 = F
	# r15 = D

	movq	$0, %r10		# j_block = 0
.L2_j_v2:
	cmpq	%r11, %r10		# compare j_block with nl
	jge	.L2_j_end

	# Check if 8 columns left
	movq	%r11, %r9
	subq	%r10, %r9		# r9 = nl - j_block
	cmpq	$8, %r9
	jl	.L2_j_tail

	vxorpd	%ymm0, %ymm0		# acc = 0

	movq	$0, %rcx		# k = 0
.L2_k:
	cmpq	%r8, %rcx		# compare with nm
	je	.L2_k_end

	# Load C[i, k]
	movsd	(%r9, %rcx, 8), %xmm1	# No, r9 is nl - j_block. We need ptr_C_row.
	# We overwrote r9. Let's use r9 for ptr_C_row, r10 for j_block, r11 for nl, r12 for C? No.
	# Let's just compute addresses.
	# C[i, k] = C + (i*nm + k)*8
	# D[k, j] = D + (k*nl + j)*8

	movq	%rax, %r9
	imulq	%r8, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	%r13, %r9
	movsd	(%r9), %xmm1

	vmovddup	%ymm1, %xmm1

	# D[k, j_block..j_block+7]
	movq	%rcx, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r15, %r9
	vmovapd	%ymm2, (%r9)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rcx
	jmp	.L2_k

.L2_k_end:
	# Store to F[i, j_block..j_block+7]
	# F is nj x nl. F[i, j] = F + (i*nl + j)*8
	movq	%rax, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r14, %r9
	vmovapd	%ymm0, (%r9)

	addq	$8, %r10
	jmp	.L2_j_v2

.L2_j_tail:
	movq	%r11, %r9
	subq	%r10, %r9		# r9 = nl - j_block
.L2_j_tail_loop:
	cmpq	%r11, %r10
	jge	.L2_j_end

	movsd	$0.0, %xmm0
	movq	$0, %rcx
.L2_j_tail_k:
	cmpq	%r8, %rcx
	je	.L2_j_tail_k_end

	# C[i, k]
	movq	%rax, %r9
	imulq	%r8, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	%r13, %r9
	movsd	(%r9), %xmm1

	# D[k, j]
	movq	%rcx, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r15, %r9
	movsd	(%r9), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.L2_j_tail_k

.L2_j_tail_k_end:
	# Store F[i, j]
	movq	%rax, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r14, %r9
	movsd	%xmm0, (%r9)

	addq	$1, %r10
	jmp	.L2_j_tail_loop

.L2_j_end:
	addq	$1, %rax
	jmp	.L2_i

.L2_i_end:

	# =================================================================
	# Part 3: G = E * F
	# ni x nl = (ni x nj) * (nj x nl)
	# Loop i (0 to ni-1)
	#   Loop j_block (0 to nl-8 step 8)
	#     acc = 0
	#     Loop k (0 to nj-1)
	#       e = E[i, k]
	#       f_vec = F[k, j_block..j_block+7]
	#       acc += e * f_vec
	#     G[i, j_block..j_block+7] = acc
	#   Handle tail
	# =================================================================

	movq	$0, %rax		# i = 0
.L3_i:
	cmpq	%rdi, %rax
	je	.L3_i_end

	movq	$0, %r10		# j_block = 0
.L3_j:
	cmpq	%r11, %r10		# compare with nl
	jge	.L3_j_end

	movq	%r11, %r9
	subq	%r10, %r9
	cmpq	$8, %r9
	jl	.L3_j_tail

	vxorpd	%ymm0, %ymm0

	movq	$0, %rcx		# k = 0
.L3_k:
	cmpq	%rsi, %rcx		# compare with nj
	je	.L3_k_end

	# E[i, k]
	movq	%rax, %r9
	imulq	%rsi, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	[rsp+40], %r9	# E
	movsd	(%r9), %xmm1

	vmovddup	%ymm1, %xmm1

	# F[k, j_block..j_block+7]
	movq	%rcx, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r14, %r9
	vmovapd	%ymm2, (%r9)

	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%rcx
	jmp	.L3_k

.L3_k_end:
	# Store to G[i, j_block..j_block+7]
	# G is ni x nl. G[i, j] = G + (i*nl + j)*8
	movq	%rax, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%rax, %r9		# No, rax is i. We need G base.
	# G is in [rsp+40]? No, G is in rax? No, we loaded G in rax earlier.
	# Let's reload G.
	movq	[rsp+88], %rax	# G
	addq	%r9, %rax
	vmovapd	%ymm0, (%rax)

	addq	$8, %r10
	jmp	.L3_j

.L3_j_tail:
	movq	%r11, %r9
	subq	%r10, %r9
.L3_j_tail_loop:
	cmpq	%r11, %r10
	jge	.L3_j_end

	movsd	$0.0, %xmm0
	movq	$0, %rcx
.L3_j_tail_k:
	cmpq	%rsi, %rcx
	je	.L3_j_tail_k_end

	# E[i, k]
	movq	%rax, %r9
	imulq	%rsi, %r9
	addq	%rcx, %r9
	shlq	$3, %r9
	addq	[rsp+40], %r9
	movsd	(%r9), %xmm1

	# F[k, j]
	movq	%rcx, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	addq	%r14, %r9
	movsd	(%r9), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.L3_j_tail_k

.L3_j_tail_k_end:
	# Store G[i, j]
	movq	%rax, %r9
	imulq	%r11, %r9
	addq	%r10, %r9
	shlq	$3, %r9
	movq	[rsp+88], %rax	# G
	addq	%r9, %rax
	movsd	%xmm0, (%rax)

	addq	$1, %r10
	jmp	.L3_j_tail_loop

.L3_j_end:
	addq	$1, %rax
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
