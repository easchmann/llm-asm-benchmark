	.file	"cholesky.S"
	.text
	.globl	cholesky
	.type	cholesky, @function

# 8 bytes of zero for double
	.section .rodata
.Lzero:
	.value	8, .double 0.0
	.section .text

cholesky:
.LFB0:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save caller-saved xmm registers (xmm0-xmm3 are enough for us)
	subq	$32, %rsp
	movaps	%xmm0, (%rsp)
	movaps	%xmm1, 16(%rsp)
	movaps	%xmm2, 32(%rsp)
	movaps	%xmm3, 48(%rsp)

	movq	%rdi, %r15      # n
	movq	%rsi, %r14      # A (base pointer)

	# k loop: k = 0 to n-1
	movq	$0, %r12        # k

.Lk_loop:
	cmpq	%r15, %r12
	jge	.Ldone

	# --- Step 1: compute s = A[k][k] - sum_{j=0}^{k-1} A[k][j]^2 ---

	# Compute base offset for row k: k*n
	movq	%r15, %rbx
	imulq	%r12, %rbx         # rbx = k * n

	# Compute index of A[k][k] = k*n + k = k*(n+1)
	movq	%r15, %r13
	incq	%r13                  # r13 = n+1
	imulq	%r12, %r13          # r13 = k*(n+1)
	leaq	(%r14,%r13,8), %r13  # r13 = &A[k][k]

	# Load A[k][k]
	movsd	0(%r13), %xmm0       # xmm0 = A[k][k]

	# Sum of squares: sum_sq = 0.0
	movsd	.Lzero(%rip), %xmm2  # xmm2 = 0.0
	movq	$0, %r12               # We need a separate counter; use r10 instead
	# Actually, we can't use r12 as it's our k loop variable. Let me use r10.
	movq	$0, %r10              # j counter
.Lsum_sq_loop:
	cmpq	%r12, %r10
	jge	.Lend_sum_sq
	# idx = k*n + j
	# rbx was k*n, but we may have clobbered it. Let's recompute or save.
	# Actually rbx = k*n from above. But we used r13. Let me save k*n.
	# Let me restructure: compute k*n once and keep it.
	
	# Let me redo: save k*n in rbx before the sum loop
	# Actually, rbx is still k*n from before. Let me verify:
	# After: movq %r15, %rbx; imulq %r12, %rbx => rbx = k*n
	# Then we did: movq %r15, %r13; incq %r13; imulq %r12, %r13; leaq (%r14,%r13,8), %r13
	# rbx is untouched, so rbx = k*n is still valid.
	
	addq	%r10, %rbx          # rbx = k*n + j
	leaq	(%r14,%rbx,8), %rbx
	movsd	0(%rbx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	incq	%r10
	jmp	.Lsum_sq_loop
.Lend_sum_sq:

	# We need to restore rbx to k*n for later use (computing L[k][j])
	# Actually, we'll recompute it as needed. Let's just recompute.

	# xmm0 = A[k][k], xmm2 = sum_sq
	# val = A[k][k] - sum_sq
	subsd	%xmm2, %xmm0

	# Check if val <= 0 (not positive definite)
	# Use ucomisd to compare xmm0 with 0.0
	movsd	.Lzero(%rip), %xmm1
	ucomisd	%xmm1, %xmm0    # compare xmm1 (0.0) with xmm0 (val)
	# After ucomisd: if xmm0 > xmm1 (val > 0): CF=0, ZF=0, SF=0
	#                 if xmm0 == xmm1 (val == 0): ZF=1
	#                 if xmm0 < xmm1 (val < 0): CF=1
	#                 if NaN: PF=1
	# val > 0 iff CF=0 and ZF=0
	# val <= 0 iff CF=1 or ZF=1

	# If val <= 0, return k+1
	jbe	.Lval_not_pos      # jump if CF=1 or ZF=1 (val <= 0 or NaN)

	# val > 0, continue

	# Save val
	movapd	%xmm0, %xmm1   # xmm1 = val

	# Compute L[k][k] = sqrt(val)
	sqrtsd	%xmm1, %xmm1   # xmm1 = sqrt(val) = L[k][k]
	movsd	%xmm1, 0(%r13)  # Store L[k][k] into A[k][k]

	# --- Step 2: for i = k+1 to n-1, compute L[i][k] ---
	# L[i][k] = (A[i][k] - sum_{j=0}^{k-1} L[i][j] * L[k][j]) / L[k][k]
	# But since we're overwriting A in place, A[i][j] for j <= k is L[i][j] after processing.
	# Actually, at the start of iteration k, A[i][j] for i > j is still the original A[i][j].
	# Wait, no. Let me re-read the problem.

	# "only A_ij with i >= j is read"
	# "On return A_ij = L_ij for i >= j"

	# So during the computation, when we compute L[i][k] for i > k, we need:
	# L[i][k] = (A_orig[i][k] - sum_{j=0}^{k-1} L[i][j] * L[k][j]) / L[k][k]
	
	# But A_orig[i][k] is stored at A[i][k] initially, and we haven't modified A[i][k] yet 
	# (since i > k, and we only modify A[p][q] where p >= q and p is the current row being processed... 
	# wait, no. We modify A[k][k] and A[i][k] for i > k.

	# Actually, the standard Cholesky algorithm works row by row. At step k, we compute column k.
	# For row i (i >= k), L[i][k] depends on A[i][k] (original) and L[i][j], L[k][j] for j < k.
	# L[i][j] for j < k have already been computed in previous steps and stored in A[i][j].
	# L[k][j] for j < k have already been computed and stored in A[k][j].

	# So the algorithm is:
	# For k = 0 to n-1:
	#   L[k][k] = sqrt(A[k][k] - sum_{j=0}^{k-1} L[k][j]^2)
	#   For i = k+1 to n-1:
	#     L[i][k] = (A[i][k] - sum_{j=0}^{k-1} L[i][j] * L[k][j]) / L[k][k]

	# In memory:
	# A[k][j] for j <= k stores L[k][j] after step k-1 (for j < k) or is being computed now.
	# A[i][k] for i > k is the original A[i][k] before step k, and will store L[i][k] after step k.

	# So in step k:
	# 1. Compute L[k][k] using A[k][k] (which is original A[k][k] minus what? No, A[k][k] hasn't been modified yet for column k).
	#    Wait, A[k][k] is the diagonal element. It hasn't been modified by previous columns.
	#    So A[k][k] is still the original. We compute L[k][k] = sqrt(A[k][k] - sum_{j=0}^{k-1} L[k][j]^2).
	#    L[k][j] for j < k are stored in A[k][j].
	#
	# 2. For i = k+1 to n-1:
	#    L[i][k] = (A[i][k] - sum_{j=0}^{k-1} L[i][j] * L[k][j]) / L[k][k]
	#    A[i][k] is the original value (not yet modified).
	#    L[i][j] for j < k are in A[i][j].
	#    L[k][j] for j < k are in A[k][j].
	#    After computing, store L[i][k] in A[i][k].

	# This is correct. Now let me implement step 2.

	# For each i from k+1 to n-1:
	#   sum = 0.0
	#   for j = 0 to k-1:
	#     sum += A[i][j] * A[k][j]
	#   L[i][k] = (A[i][k] - sum) / L[k][k]
	#   A[i][k] = L[i][k]

	movq	%r15, %r10           # r10 = i (will be used as counter)
	cmpq	%r12, %r10           # if i <= k, skip
	jle	.Lnext_k

.Li_loop:
	# Compute row i base: i * n
	movq	%r15, %rbx
	imulq	%r10, %rbx           # rbx = i * n

	# sum = 0.0
	movsd	.Lzero(%rip), %xmm3  # xmm3 = 0.0 (accumulator)
	movq	$0, %r11              # j counter (r11 is caller-saved, we can use it)

.Lj_loop:
	cmpq	%r12, %r11
	jge	.Lend_j_loop
	# Load A[i][j] = A + (i*n + j)*8
	movq	%r15, %r12             # NO! r12 is k. I need a temp register.
	# Let me use a different approach. I'll use %rax for temporary computation.
	# Actually, I don't have free general-purpose registers easily. Let me restructure.

	# I'll reload k from r12 each time.
	# A[i][j] is at A + (i*n + j)*8
	# A[k][j] is at A + (k*n + j)*8

	# We have: r10 = i, r12 = k, r14 = A, r15 = n, r11 = j
	# Let me compute offsets.

	# offset_i_j = i*n + j
	# offset_k_j = k*n + j

	# Use rax for temp
	movq	%r10, %rax
	imulq	%r15, %rax           # rax = i*n
	addq	%r11, %rax           # rax = i*n + j
	leaq	(%r14,%rax,8), %rax  # rax = &A[i][j]
	movsd	0(%rax), %xmm2       # xmm2 = A[i][j]

	movq	%r12, %rax
	imulq	%r15, %rax           # rax = k*n
	addq	%r11, %rax           # rax = k*n + j
	leaq	(%r14,%rax,8), %rax  # rax = &A[k][j]
	movsd	0(%rax), %xmm4       # xmm4 = A[k][j] = L[k][j]

	mulsd	%xmm4, %xmm2
	addsd	%xmm2, %xmm3

	incq	%r11
	jmp	.Lj_loop
.Lend_j_loop:

	# xmm3 = sum_{j=0}^{k-1} A[i][j] * A[k][j]
	# Load A[i][k] (original)
	# offset = i*n + k
	movq	%r10, %rax
	imulq	%r15, %rax           # rax = i*n
	addq	%r12, %rax           # rax = i*n + k
	leaq	(%r14,%rax,8), %rax  # rax = &A[i][k]
	movsd	0(%rax), %xmm2       # xmm2 = A[i][k]

	# L[i][k] = (A[i][k] - sum) / L[k][k]
	subsd	%xmm3, %xmm2         # xmm2 = A[i][k] - sum
	divsd	%xmm1, %xmm2         # xmm2 = (A[i][k] - sum) / L[k][k]

	# Store L[i][k] into A[i][k]
	movsd	%xmm2, 0(%rax)

	# Next i
	incq	%r10
	cmpq	%r15, %r10
	jne	.Li_loop

.Lnext_k:
	incq	%r12
	jmp	.Lk_loop

.Lval_not_pos:
	# Return k+1
	lea	1(%r12), %rax
	jmp	.Ldone

.Ldone:
	# Restore
	movaps	(%rsp), %xmm0
	movaps	16(%rsp), %xmm1
	movaps	32(%rsp), %xmm2
	movaps	48(%rsp), %xmm3
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cholesky, .-cholesky
