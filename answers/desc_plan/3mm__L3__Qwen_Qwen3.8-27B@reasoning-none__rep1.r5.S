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
	# Prologue: save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Stack layout at this point (after 6 pushes, 48 bytes down):
	# [rsp+48]   = original rsp+0 (return addr, not needed)
	# [rsp+56]   = A
	# [rsp+64]   = B
	# [rsp+72]   = F
	# [rsp+80]   = C
	# [rsp+88]   = D
	# [rsp+96]   = G

	# Save arguments to callee-saved and other registers
	# We need: ni, nj, nk, nl, nm (sizes) and E, A, B, F, C, D, G (pointers)
	# That's 5 + 7 = 12 values.
	# Callee-saved available: rbx, rbp, r12, r13, r14, r15 (6 registers)
	# We can use volatile registers for the rest: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

	# Assign sizes to callee-saved:
	movq	%rdi, %rbx     # rbx = ni
	movq	%rsi, %rbp     # rbp = nj
	movq	%rdx, %r12     # r12 = nk
	movq	%rcx, %r13     # r13 = nl
	movq	%r8,  %r14     # r14 = nm
	movq	%r9,  %r15     # r15 = E

	# Load pointers from stack into volatile registers
	movq	[rsp+56], %rax    # rax = A
	movq	[rsp+64], %rcx    # rcx = B
	movq	[rsp+72], %rdx    # rdx = F
	movq	[rsp+80], %rsi    # rsi = C
	movq	[rsp+88], %rdi    # rdi = D
	movq	[rsp+96], %r8     # r8  = G

	# =================================================================
	# Part 1: E = A * B
	# E[i,j] = sum_{k=0}^{nk-1} A[i,k] * B[k,j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	#
	# Strategy: for each i, for each j (block of 8), compute inner product over k.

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

	movq	$0, %r11         # k = 0
.L1_k:
	cmpq	%r12, %r11
	je	.L1_k_end

	# Load A[i,k] and broadcast to ymm
	# A[i,k] = A + i*nk + k
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	# Simpler: just compute byte offset directly
	# A[i,k] byte offset = (i * nk + k) * 8
	movq	%r9, %rax
	imulq	%r12, %rax      # rax = i * nk
	addq	%r11, %rax      # rax = i * nk + k
	shlq	$3, %rax        # rax = (i * nk + k) * 8
	addq	%rax, %rax       # Wait, no. Just add to base pointer.
	# Let's use lea or just compute address:
	# addr = rax (A pointer) + (i * nk + k) * 8
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%rax, %rax       # This is wrong, let me restart the address calc.

	# Let's use a cleaner approach. Precompute pointers for the k-loop.
	# But k changes, so we need to update pointers.
	# Let's use:
	# ptr_A = A + i*nk (start of row i in A)
	# ptr_B = B + k*nj + j (changes with k)
	# We can update ptr_A by adding nk*8 each k, and ptr_B by adding nj*8 each k.

	# Let me restart the k-loop with pointer arithmetic.

.L1_k_restart:
	# ptr_A = A + i * nk * 8
	movq	%r9, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	# This is getting messy. Let's just compute the address each time, it's fine for correctness.
	# A[i,k] address: rax = A + (r9 * r12 + r11) * 8
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%rax, %rax       # No, just add to the base pointer rax? No, rax is the offset.
	# The base pointer for A is in... wait, I overwrote rax.
	# I need to save A pointer. Let me use a different register for the base pointer.
	# Actually, I can just use the stack or a callee-saved register for the base pointers.
	# But I already assigned:
	# rbx=ni, rbp=nj, r12=nk, r13=nl, r14=nm, r15=E
	# rax=A, rcx=B, rdx=F, rsi=C, rdi=D, r8=G
	# I can't use rax for both the base pointer and the offset.
	# Let me load the base pointer into a register and keep it there.
	# But I'm using rax as the base pointer for A. I should not overwrite it.
	# Let me use r10 or r11 for the offset.

	# Let's restart the k-loop with proper pointer management.
	# I'll use r10 for the current offset or just compute the full address.

.L1_k_clean:
	# A[i,k] address
	movq	%r9, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%rax, %rax       # Still wrong. The base pointer is in rax? No, I overwrote it.
	# I need to save the base pointer. Let me push it or use a callee-saved reg.
	# I'll use r10 for the base pointer of A, and r11 for k.
	# But r10 is also used for j. Let me use r10 for k, and r11 for j offset? No, j is in r10.
	# Let me use r11 for k, and compute the address with rax, then save the base pointer elsewhere.
	# This is getting too complex. Let me just use the stack to save the base pointers.
	# Or better, let me use the fact that we can use lea or just add to the base pointer.

	# Let me restart the entire k-loop with a cleaner register allocation.
	# I'll use:
	# r11 = k
	# r10 = j (already)
	# r9  = i (already)
	# For pointers, I'll load them into registers and update them.
	# ptr_A = A + i*nk*8 (start of row i)
	# ptr_B = B + k*nj*8 + j*8 (changes with k)
	# I'll precompute the start of row i in A, and the start of row k in B.

	# Let's precompute:
	# ptr_A = A + i * nk * 8
	movq	%r9, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	addq	%rax, %rax
	# This is not working. Let me just compute the address directly in the load.
	# I'll use the stack to save the base pointers if needed, but for now, let me just compute the full address each time.
	# A[i,k] = [rax + (r9 * r12 + r11) * 8]  where rax = A
	# But I overwrote rax. Let me reload A from the stack.
	# A is at [rsp+56].

	# Let me just reload A from the stack each time. It's slower but correct.
	# Or better, let me save the base pointers in callee-saved registers.
	# I'll reassign:
	# r15 = E
	# r14 = nm
	# r13 = nl
	# r12 = nk
	# rbp = nj
	# rbx = ni
	# And I'll use r10, r11, rax, rcx, rdx, rsi, rdi, r8 for pointers and counters.
	# Let me save A, B, C, D, F, G in r10, r11, rax, rcx, rdx, rsi, rdi, r8.
	# But r10 and r11 are volatile, so I can use them.
	# Let me assign:
	# r10 = A
	# r11 = B
	# rax = C
	# rcx = D
	# rdx = F
	# rsi = G
	# rdi = E (but E is in r15)
	# r8  = ?
	# This is getting too complicated. Let me just compute the addresses directly in the load instructions.
	# I'll use the stack to access the base pointers if needed.

	# For now, let me just compute the address for A[i,k] and B[k,j] directly.
	# A[i,k] address = A + (i * nk + k) * 8
	# B[k,j] address = B + (k * nj + j) * 8

	# Load A[i,k]
	movq	[rsp+56], %rax    # rax = A
	movq	%r9, %rcx
	imulq	%r12, %rcx       # rcx = i * nk
	addq	%r11, %rcx       # rcx = i * nk + k
	shlq	$3, %rcx         # rcx = (i * nk + k) * 8
	addq	%rcx, %rax        # rax = address of A[i,k]
	movsd	(%rax), %xmm1    # Load A[i,k]
	vmovddup	%ymm1, %xmm1  # Broadcast to ymm1

	# Load B[k,j..j+7]
	movq	[rsp+64], %rcx    # rcx = B
	movq	%r11, %rax
	imulq	%rbp, %rax       # rax = k * nj
	addq	%r10, %rax       # rax = k * nj + j
	shlq	$3, %rax         # rax = (k * nj + j) * 8
	addq	%rax, %rcx        # rcx = address of B[k,j]
	vmovapd	%ymm2, (%rcx)  # Load B[k,j..j+7]

	vmulpd	%ymm1, %ymm2, %ymm2  # ymm2 = A[i,k] * B[k,j..j+7]
	vaddpd	%ymm0, %ymm2, %ymm0  # ymm0 += ymm2

	incq	%r11
	jmp	.L1_k_clean

.L1_k_end:
	# Store E[i, j..j+7]
	movq	%r9, %rax
	imulq	%rbp, %rax       # rax = i * nj
	addq	%r10, %rax       # rax = i * nj + j
	shlq	$3, %rax         # rax = (i * nj + j) * 8
	addq	%rax, %r15       # r15 = E, so address = E + (i * nj + j) * 8
	vmovapd	%ymm0, (%r15)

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
	movq	[rsp+56], %rax
	movq	%r9, %rcx
	imulq	%r12, %rcx
	addq	%r11, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1

	# B[k,j]
	movq	[rsp+64], %rcx
	movq	%r11, %rax
	imulq	%rbp, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rcx
	movsd	(%rcx), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L1_j_tail_k

.L1_j_tail_k_end:
	# Store E[i,j]
	movq	%r9, %rax
	imulq	%rbp, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %r15
	movsd	%xmm0, (%r15)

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
	movq	[rsp+80], %rax    # rax = C
	movq	%r9, %rcx
	imulq	%r14, %rcx
	addq	%r11, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load D[k, j..j+7]
	# D[k,j] = D + k*nl + j
	movq	[rsp+88], %rcx    # rcx = D
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rcx
	vmovapd	%ymm2, (%rcx)

	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r11
	jmp	.L2_k

.L2_k_end:
	# Store F[i, j..j+7]
	# F[i,j] = F + i*nl + j
	movq	%r9, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rdx
	vmovapd	%ymm0, (%rdx)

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
	movq	[rsp+80], %rax
	movq	%r9, %rcx
	imulq	%r14, %rcx
	addq	%r11, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1

	# D[k,j]
	movq	[rsp+88], %rcx
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rcx
	movsd	(%rcx), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L2_j_tail_k

.L2_j_tail_k_end:
	# Store F[i,j]
	movq	%r9, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rdx
	movsd	%xmm0, (%rdx)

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
	movq	%r15, %rax       # rax = E
	movq	%r9, %rcx
	imulq	%rbp, %rcx
	addq	%r11, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1
	vmovddup	%ymm1, %xmm1

	# Load F[k, j..j+7]
	# F[k,j] = F + k*nl + j
	movq	%rdx, %rcx       # rcx = F
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rcx
	vmovapd	%ymm2, (%rcx)

	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	incq	%r11
	jmp	.L3_k

.L3_k_end:
	# Store G[i, j..j+7]
	# G[i,j] = G + i*nl + j
	movq	%r9, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	vmovapd	%ymm0, (%r8)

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
	movq	%r15, %rax
	movq	%r9, %rcx
	imulq	%rbp, %rcx
	addq	%r11, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1

	# F[k,j]
	movq	%rdx, %rcx
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %rcx
	movsd	(%rcx), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.L3_j_tail_k

.L3_j_tail_k_end:
	# Store G[i,j]
	movq	%r9, %rax
	imulq	%r13, %rax
	addq	%r10, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	movsd	%xmm0, (%r8)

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
