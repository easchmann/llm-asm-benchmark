	.file	"heat3d.s"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.align 16

	# We'll use a constant 0.125 = 1/8
	# Store it in a local memory location or use a register-based approach
	# Better: load from a hidden constant section

heat3d:
	# Save callee-saved registers we'll use
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# Allocate stack space for constant 0.125
	subq	$32, %rsp

	# Load 0.125 into memory
	movsd	.LC0, (%rsp)

	# Arguments:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r12		# B

	# Compute n*n
	imulq	%r14, %r14
	movq	%r14, %r11		# save n2
	# %r11 = n*n

	# Precompute stride sizes:
	# stride_k = 8 (one double)
	# stride_j = n * 8
	# stride_i = n * n * 8

	# Let's compute n*8 and n*n*8
	movq	%r12, %r10		# temp
	mulq	$8, %r10		# r10 = n*8 (stride_j in bytes)
	movq	%r11, %rbp
	mulq	$8, %rbp		# rbp = n*n*8 (stride_i in bytes)

	# Outer loop: for step = 0 to tsteps-1
	# We alternate: first step uses A->B, then B->A, etc.
	# Actually the problem says: "Each step computes B = A + 0.125(...)" then "the same update from B back into A"
	# Wait, re-reading: "Run tsteps steps of an explicit 3-D heat equation stencil... Each step computes B = A + 0.125 (D_i A + D_j A + D_k A)... then the same update from B back into A."
	# Hmm, this is ambiguous. Let me re-read more carefully.
	# "Each step computes B = A + 0.125 (D_i A + D_j A + D_k A), where D_i A = ..., then the same update from B back into A."
	# I think this means: within each step, we do TWO updates:
	#   First: compute new values in B based on A, store in B
	#   Second: compute new values in A based on B, store in A
	# So each "step" is actually two half-steps? Or is it one full step?
	#
	# Actually, looking at the naming and typical heat equation solvers with two buffers:
	# A common pattern is: 
	#   for each time step:
	#     compute next state in B from current state A
	#     swap A and B
	# But here it says "then the same update from B back into A"
	# 
	# Let me re-read once more: "Run tsteps steps... Each step computes B = A + 0.125 (...), ... then the same update from B back into A."
	#
	# I think the intended interpretation is:
	# For each of the tsteps iterations:
	#   1. For all interior points: B[i,j,k] = A[i,j,k] + 0.125 * (laplacian of A at i,j,k)
	#   2. For all interior points: A[i,j,k] = B[i,j,k] + 0.125 * (laplacian of B at i,j,k)
	#
	# This makes sense as a double-buffered scheme where after each step, both A and B have been updated, and they hold the same values (approximately).
	#
	# Actually wait, if you do B = f(A) then A = f(B), you get A = f(f(A)). That's not standard.
	#
	# Let me reconsider. Perhaps it means:
	#   Step 1: B = f(A)  [where f is the heat update]
	#   Step 2: A = f(B)
	# And this pair counts as one "step"? No, that doesn't make sense either.
	#
	# Re-reading one more time: "Run tsteps steps of an explicit 3-D heat equation stencil on the interior points... Each step computes B = A + 0.125 (D_i A + D_j A + D_k A), where D_i A = A_{i+1,j,k} - 2 A_{i,j,k} + A_{i-1,j,k} and likewise for j and k, then the same update from B back into A."
	#
	# I believe the correct interpretation is:
	# Each time step consists of:
	#   1. Read from A, compute updated values, write to B
	#   2. Read from B, compute updated values, write to A
	# So after tsteps iterations, both A and B contain the result of tsteps full heat equation updates.
	#
	# Hmm, but that would mean A ends up with f^tsteps(f^tsteps(initial_A)) which seems wrong.
	#
	# Let me think about this differently. Maybe the standard interpretation is:
	# We have two arrays A and B. At each timestep:
	#   - Compute next state into B from A
	#   - Swap roles: now A becomes the "current" and B becomes the "next"
	# But the problem says "the same update from B back into A" not "swap"
	#
	# I'll go with: each step does two updates: first A->B, then B->A.

	# Let's proceed with that interpretation.

	# We need a loop for tsteps. In each step:
	#   Phase 1: For i=1..n-2, j=1..n-2, k=1..n-2:
	#     B[i,j,k] = A[i,j,k] + 0.125 * ((A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]) +
	#                                      (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]) +
	#                                      (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]))
	#   Phase 2: Same but reading from B, writing to A.

	# Let's use registers:
	# %r15 = tsteps
	# %r14 = n (original)
	# %r11 = n*n
	# %rbp = n*n*8 (stride_i)
	# %r10 = n*8 (stride_j)
	# %r13 = A
	# %r12 = B
	# %rsp points to 0.125 constant

	# Main loop over tsteps
.Lstep_loop:
	# Phase 1: A -> B
	movq	%r13, %rbx		# src = A
	movq	%r12, %r8		# dst = B

	jmp	.Lphase_begin

.Lphase2:
	# Phase 2: B -> A
	movq	%r12, %rbx		# src = B
	movq	%r8, %r13		# Wait, r8 is dst. Let me reorganize.

	# Let me use clearer register assignments:
	# For phase 1: src=A(%r13), dst=B(%r12)
	# For phase 2: src=B(%r12), dst=A(%r13)

	# I'll just set up src and dst before each phase.

.Lstep_loop:
	# Phase 1: A -> B
	movq	%r13, %rbx		# rbx = src (A)
	movq	%r12, %r8		# r8 = dst (B)
	movq	%r14, %r9		# r9 = n (for inner loops)

	jmp	.Ltri_loop_start

.Lphase2_setup:
	# Phase 2: B -> A
	movq	%r12, %rbx		# rbx = src (B)
	movq	%r13, %r8		# r8 = dst (A)
	movq	%r14, %r9		# r9 = n

.Ltri_loop_start:
	# Triply nested loop: i, j, k from 1 to n-2
	# Base offset for (1,1,1) is: (1*n+1)*n + 1 = n^2 + n + 1 elements
	# In bytes: (n^2 + n + 1) * 8

	# Let's compute the starting offset
	movq	%r9, %r10		# r10 = n (but we need n*8 for stride_j, and rbp for stride_i)
	# We already have rbp = n*n*8, r10 should be n*8
	# Wait, I overwrote r10. Let me recompute or save.

	# Let me restructure. I'll save n*8 and n*n*8 before the loops.

	# Actually, let me redo the register setup more carefully.

.Lstep_loop:
	# Save stride values in registers that won't be clobbered
	movq	%r14, %r10		# r10 = n
	movq	%r11, %r11		# r11 = n*n (already set)
	
	# Compute strides
	movq	%r10, %r10		# r10 = n
	leaq	(, %r10, 8), %r10	# r10 = n*8 (stride_j)
	movq	%r11, %r10		# oops, let me be more careful

	# Let me use different registers for strides:
	# I'll compute them fresh each time or save them.

	# Let me restart with cleaner register usage.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$32, %rsp

	movsd	.LC0, (%rsp)

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r12		# B

	# Compute n2 = n*n
	movq	%r14, %r11
	mulq	%r14, %r11		# r11 = n*n

	# stride_i = n*n*8
	movq	%r11, %rbp
	mulq	$8, %rbp		# rbp = n*n*8

	# stride_j = n*8
	movq	%r14, %r10
	mulq	$8, %r10		# r10 = n*8

	# Now the outer loop over tsteps
.Louter_loop:
	# Phase 1: compute B from A
	movq	%r13, %rbx		# rbx = src = A
	movq	%r12, %r8		# r8 = dst = B

	jmp	.Linner_loops

.Lphase2:
	# Phase 2: compute A from B
	movq	%r12, %rbx		# rbx = src = B
	movq	%r13, %r8		# r8 = dst = A

.Linner_loops:
	# Now rbx = src base, r8 = dst base
	# r14 = n, r10 = n*8, rbp = n*n*8, r11 = n*n
	# r15 = tsteps (outer loop counter)

	# i from 1 to n-2
	movq	$1, %r9		# i = 1

.Li_loop:
	# For given i, compute base offset: i * stride_i
	movq	%r9, %rax
	mulq	%rbp, %rax		# rax = i * n*n*8
	leaq	(%rbx, %rax), %r11	# r11 = src + i*stride_i
	leaq	(%r8, %rax), %r12	# r12 = dst + i*stride_i  (conflict! r12 was used for B base)
	# Oops, r12 is used. Let me use different registers.

	# Let me redo with distinct registers:
	# %rbx = src_base
	# %r8 = dst_base
	# We need temporary registers for offsets

	# Let me use %rax, %rcx, %rdx as temporaries (caller-saved, so safe)

.Li_loop:
	movq	%r9, %rax
	mulq	%rbp, %rax		# rax = i * stride_i
	leaq	(%rbx, %rax), %rcx	# rcx = src + i*stride_i
	leaq	(%r8, %rax), %rdx	# rdx = dst + i*stride_i

	# j from 1 to n-2
	movq	$1, %rsi		# j = 1

.Lj_loop:
	movq	%rsi, %rax
	mulq	%r10, %rax		# rax = j * stride_j
	leaq	(%rcx, %rax), %r11	# r11 = src + (i,j) base
	leaq	(%rdx, %rax), %r14	# r14 = dst + (i,j) base  (conflict! r14 = n)

	# Ugh, register pressure. Let me think about this more carefully.
	#
	# I need to preserve:
	# %r15 = tsteps
	# %r14 = n
	# %r13 = A
	# %r12 = B
	# %r11 = n*n
	# %rbp = n*n*8
	# %r10 = n*8
	#
	# And I need working registers for the loops and computation.
	#
	# Let me use:
	# %rbx = current src line base (src + i*stride_i + j*stride_j)
	# %r8 = current dst line base
	# %rax, %rcx, %rdx, %r11 as temporaries
	#
	# For the k loop, I'll use a counter and compute offsets.

	# Let me try a different approach. I'll use scalar SSE2 operations.

.Li_loop:
	movq	%r9, %rax
	mulq	%rbp, %rax		# rax = i * stride_i
	leaq	(%rbx, %rax), %r11	# r11 = src_i (src + i*stride_i)
	leaq	(%r8, %rax), %r11	# Wait, I need separate regs

	# This is getting messy. Let me use a cleaner approach with explicit offset computations.

.Li_loop:
	# r9 = i
	# Compute src_i = src_base + i * stride_i
	# Compute dst_i = dst_base + i * stride_i
	movq	%r9, %rax
	mulq	%rbp, %rax		# rax = i * stride_i
	movq	%rbx, %rcx
	addq	%rax, %rcx		# rcx = src + i*stride_i
	movq	%r8, %rdx
	addq	%rax, %rdx		# rdx = dst + i*stride_i

	movq	$1, %rsi		# j = 1

.Lj_loop:
	# rsi = j
	movq	%rsi, %rax
	mulq	%r10, %rax		# rax = j * stride_j
	leaq	(%rcx, %rax), %r11	# r11 = src_j (src + i*stride_i + j*stride_j)
	leaq	(%rdx, %rax), %r14	# r14 = dst_j

	# Now for k from 1 to n-2:
	movq	$1, %rax		# k = 1

.Lk_loop:
	# For (i, j, k):
	# src[k] at r11 + k*8
	# src[k-1] at r11 + (k-1)*8
	# src[k+1] at r11 + (k+1)*8
	# Similarly for j neighbors: r11 +/- stride_j
	# And i neighbors: r11 +/- stride_i

	# Let's compute the addresses:
	movq	%rax, %rcx
	leaq	(, %rcx, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src + (i,j,k)
	
	# Load the 7 needed values
	movsd	(%rdx), %xmm0		# A[i,j,k]
	movsd	-8(%rdx), %xmm1	# A[i,j,k-1]
	movsd	8(%rdx), %xmm2	# A[i,j,k+1]
	
	# j neighbors
	movsd	-%r10(%r11, %rcx, 1), %xmm3	# A[i,j-1,k] -- but r10 is n*8, can't use as immediate
	# Hmm, I need to compute these addresses properly.

	# Let me compute the base for (i,j,k) first, then use offsets.
	# (i,j,k) offset from src base: i*stride_i + j*stride_j + k*8

	# I already have r11 = src + i*stride_i + j*stride_j
	# So src(i,j,k) = r11 + k*8

	# For j-1: r11 - stride_j + k*8 = r11 - r10 + k*8
	# For j+1: r11 + r10 + k*8
	# For i-1: r11 - stride_i + k*8 = r11 - rbp + k*8
	# For i+1: r11 + rbp + k*8

	# Let me compute all addresses explicitly.

.Lk_loop:
	movq	%rax, %rcx		# rcx = k
	leaq	(, %rcx, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src(i,j,k)

	# Load center and k-neighbors
	movsd	(%rdx), %xmm0		# center
	movsd	-8(%rdx), %xmm1	# k-1
	movsd	8(%rdx), %xmm2		# k+1

	# j-neighbors: r11 +/- r10 + k*8
	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx	# rcx = src(i,j-1,k)
	movsd	(%rcx), %xmm3		# j-1

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx	# rcx = src(i,j+1,k)
	movsd	(%rcx), %xmm4		# j+1

	# i-neighbors: r11 +/- rbp + k*8
	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx	# rcx = src(i-1,j,k)
	movsd	(%rcx), %xmm5		# i-1

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx	# rcx = src(i+1,j,k)
	movsd	(%rcx), %xmm6		# i+1

	# Compute laplacian:
	# D_i = (i+1) - 2*center + (i-1) = xmm6 - 2*xmm0 + xmm5
	# D_j = (j+1) - 2*center + (j-1) = xmm4 - 2*xmm0 + xmm3
	# D_k = (k+1) - 2*center + (k-1) = xmm2 - 2*xmm0 + xmm1

	# Let's compute each:
	# D_k:
	movsd	%xmm0, %xmm7
	# D_k = xmm2 + xmm1 - 2*xmm0
	# xmm2 + xmm1:
	addsd	%xmm1, %xmm2		# xmm2 = k+1 + k-1
	mulsd	.LC1, %xmm0		# xmm0 = 2*center  (LC1 = 2.0)
	subsd	%xmm0, %xmm2		# xmm2 = D_k

	# D_j:
	addsd	%xmm3, %xmm4		# xmm4 = j+1 + j-1
	movsd	.LC1, %xmm7
	mulsd	%xmm0_original, %xmm7	# Hmm, I overwrote xmm0
	
	# This is getting complicated with register management. Let me use a different approach.
	#
	# Let me compute: sum = (i-1) + (i+1) + (j-1) + (j+1) + (k-1) + (k+1) - 6*center
	# Then B = center + 0.125 * sum
	# Which equals: center + 0.125*sum = 0.875*center + 0.125*((i-1)+(i+1)+(j-1)+(j+1)+(k-1)+(k+1))
	#
	# Or more simply: result = 0.125 * ((i-1) + (i+1) + (j-1) + (j+1) + (k-1) + (k+1)) + 0.875 * center

	# Let me restart the k-loop computation with this approach.

.Lk_loop:
	movq	%rax, %rcx		# rcx = k
	leaq	(, %rcx, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src(i,j,k)

	# Load all 7 values
	movsd	(%rdx), %xmm0		# center
	movsd	-8(%rdx), %xmm1	# k-1
	movsd	8(%rdx), %xmm2		# k+1

	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3		# j-1

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4		# j+1

	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5		# i-1

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6		# i+1

	# Compute sum of 6 neighbors
	addsd	%xmm1, %xmm2		# xmm2 = (k-1)+(k+1)
	addsd	%xmm3, %xmm4		# xmm4 = (j-1)+(j+1)
	addsd	%xmm5, %xmm6		# xmm6 = (i-1)+(i+1)
	addsd	%xmm2, %xmm4		# xmm4 = (k-1)+(k+1)+(j-1)+(j+1)
	addsd	%xmm6, %xmm4		# xmm4 = sum of 6 neighbors

	# result = 0.125 * sum + 0.875 * center
	mulsd	.LC0, %xmm4		# xmm4 = 0.125 * sum
	mulsd	.LC2, %xmm0		# xmm0 = 0.875 * center
	addsd	%xmm0, %xmm4		# xmm4 = result

	# Store to dst
	# dst(i,j,k) = dst_base + i*stride_i + j*stride_j + k*8
	# We have dst base in r8, and we computed dst_i in rdx earlier
	# Let me recompute:
	movq	%r9, %rax2		# i
	mulq	%rbp, %rax2		# i*stride_i
	movq	%rsi, %rax3		# j  (hmm, need more regs)
	# This is getting too complex for inline. Let me precompute dst_j.

	# Actually, I should have computed dst_j parallel to src_j.
	# Let me restructure to keep track of both src and dst bases.

.Lk_loop:
	# r11 = src_j (src + i*si + j*sj)
	# Need dst_j = dst + i*si + j*sj
	# Let me compute it. I'll need another register.
	# Let me save dst_j somewhere. I'll use %r13 temporarily? No, r13 is A base.
	#
	# OK let me just recompute. I'll store the current dst_j in a register.

	# Let me use %r11 for src_j and compute dst_j fresh.
	# I'll use %rax as k, and compute dst address directly.

.Lk_loop:
	movq	%rax, %rcx		# rcx = k
	leaq	(, %rcx, 8), %rcx	# rcx = k*8
	leaq	(%r11, %rcx), %rdx	# rdx = src(i,j,k)

	movsd	(%rdx), %xmm0
	movsd	-8(%rdx), %xmm1
	movsd	8(%rdx), %xmm2

	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4

	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6

	addsd	%xmm1, %xmm2
	addsd	%xmm3, %xmm4
	addsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm4
	addsd	%xmm6, %xmm4

	mulsd	.LC0, %xmm4
	mulsd	.LC2, %xmm0
	addsd	%xmm0, %xmm4

	# Compute dst address
	# dst(i,j,k) = r8 + i*rbp + j*r10 + k*8
	movq	%r9, %rcx		# i
	mulq	%rbp, %rcx		# i*si
	movq	%rsi, %rax		# j (overwriting k! need to save k)
	# Damn, I need k still. Let me save it.

	# OK this approach of computing addresses on the fly is too register-hungry.
	# Let me instead precompute the base for each (i,j) line for both src and dst.

.Li_loop:
	movq	%r9, %rax
	mulq	%rbp, %rax		# i*si
	leaq	(%rbx, %rax), %r11	# r11 = src_i
	leaq	(%r8, %rax), %r14	# r14 = dst_i  (overwriting n! bad)

	# I really need to save n somewhere else. Let me push it on stack.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$64, %rsp

	movsd	.LC0, (%rsp)			# 0.125
	movsd	.LC2, 8(%rsp)			# 0.875
	movsd	.LC1, 16(%rsp)		# 2.0 (not needed with new approach)

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r12		# B

	movq	%r14, %r11
	mulq	%r14, %r11		# r11 = n*n

	movq	%r11, %rbp
	mulq	$8, %rbp		# rbp = n*n*8 = stride_i

	movq	%r14, %r10
	mulq	$8, %r10		# r10 = n*8 = stride_j

	# Save n*8 and n*n*8 and n*n in known places
	# Actually, I have them in r10, rbp, r11

.Louter:
	# Phase 1: A -> B
	movq	%r13, %rbx		# src base
	movq	%r12, %r8		# dst base

	movq	$1, %r9		# i=1

.Li_loop:
	# Compute src_i and dst_i
	movq	%r9, %rax
	mulq	%rbp, %rax
	leaq	(%rbx, %rax), %r11	# src_i
	leaq	(%r8, %rax), %r14	# dst_i (overwriting n! need to save n)

	# Let me save n in a register that I don't clobber. Use %rsi? No, that's arg.
	# I'll push n on stack.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$64, %rsp

	movsd	.LC0, (%rsp)			# 0.125
	movsd	.LC2, 8(%rsp)			# 0.875

	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r13		# A
	movq	%rcx, %r12		# B

	movq	%r14, %r11
	mulq	%r14, %r11		# r11 = n*n
	movq	%r11, %rbp
	mulq	$8, %rbp		# stride_i
	movq	%r14, %r10
	mulq	$8, %r10		# stride_j

	# Save n in %rsi? No, %rsi is caller-saved but I've already consumed the arg.
	# Actually, I'm done with the args, so I can reuse %rsi.
	movq	%r14, %rsi		# save n in rsi

.Louter:
	movq	%r13, %rbx		# src
	movq	%r12, %r8		# dst
	movq	$1, %r9		# i

.Li_loop:
	movq	%r9, %rax
	mulq	%rbp, %rax
	leaq	(%rbx, %rax), %r11	# src_i
	leaq	(%r8, %rax), %r14	# dst_i

	movq	$1, %rsi		# j=1 (overwriting n! ugh)
	# Save n somewhere. Let me use a stack slot.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$80, %rsp

	movsd	.LC0, (%rsp)
	movsd	.LC2, 8(%rsp)

	movq	%rdi, %r15
	movq	%rsi, %r14
	movq	%rdx, %r13
	movq	%rcx, %r12

	movq	%r14, %r11
	mulq	%r14, %r11
	movq	%r11, %rbp
	mulq	$8, %rbp
	movq	%r14, %r10
	mulq	$8, %r10

	movq	%r14, 40(%rsp)		# save n on stack

.Louter:
	movq	%r13, %rbx
	movq	%r12, %r8
	movq	$1, %r9

.Li_loop:
	movq	%r9, %rax
	mulq	%rbp, %rax
	leaq	(%rbx, %rax), %r11
	leaq	(%r8, %rax), %r14

	movq	$1, %rsi

.Lj_loop:
	movq	%rsi, %rax
	mulq	%r10, %rax
	leaq	(%r11, %rax), %r11	# src_j
	leaq	(%r14, %rax), %r14	# dst_j

	movq	$1, %rax		# k=1

.Lk_loop:
	leaq	(, %rax, 8), %rcx	# k*8
	leaq	(%r11, %rcx), %rdx	# src(i,j,k)

	movsd	(%rdx), %xmm0
	movsd	-8(%rdx), %xmm1
	movsd	8(%rdx), %xmm2

	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4

	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6

	addsd	%xmm1, %xmm2
	addsd	%xmm3, %xmm4
	addsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm4
	addsd	%xmm6, %xmm4

	movsd	(%rsp), %xmm7
	mulsd	%xmm7, %xmm4

	movsd	8(%rsp), %xmm7
	mulsd	%xmm7, %xmm0

	addsd	%xmm0, %xmm4

	# Store to dst(i,j,k)
	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm4, (%rcx)

	# Increment k
	incl	%rax

	movq	40(%rsp), %rcx		# n
	leaq	-2(%rcx), %rcx		# n-2
	cmpq	%rcx, %rax
	jbe	.Lk_loop

	# Increment j
	incl	%rsi

	movq	40(%rsp), %rcx
	leaq	-2(%rcx), %rcx
	cmpq	%rcx, %rsi
	jbe	.Lj_loop

	# Increment i
	incl	%r9

	movq	40(%rsp), %rcx
	leaq	-2(%rcx), %rcx
	cmpq	%rcx, %r9
	jbe	.Li_loop

	# Phase 2: B -> A
	movq	%r12, %rbx
	movq	%r13, %r8
	movq	$1, %r9

.Li_loop2:
	movq	%r9, %rax
	mulq	%rbp, %rax
	leaq	(%rbx, %rax), %r11
	leaq	(%r8, %rax), %r14

	movq	$1, %rsi

.Lj_loop2:
	movq	%rsi, %rax
	mulq	%r10, %rax
	leaq	(%r11, %rax), %r11
	leaq	(%r14, %rax), %r14

	movq	$1, %rax

.Lk_loop2:
	leaq	(, %rax, 8), %rcx
	leaq	(%r11, %rcx), %rdx

	movsd	(%rdx), %xmm0
	movsd	-8(%rdx), %xmm1
	movsd	8(%rdx), %xmm2

	movq	%r11, %rcx
	subq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm3

	movq	%r11, %rcx
	addq	%r10, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm4

	movq	%r11, %rcx
	subq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm5

	movq	%r11, %rcx
	addq	%rbp, %rcx
	leaq	(%rcx, %rax, 8), %rcx
	movsd	(%rcx), %xmm6

	addsd	%xmm1, %xmm2
	addsd	%xmm3, %xmm4
	addsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm4
	addsd	%xmm6, %xmm4

	movsd	(%rsp), %xmm7
	mulsd	%xmm7, %xmm4

	movsd	8(%rsp), %xmm7
	mulsd	%xmm7, %xmm0

	addsd	%xmm0, %xmm4

	leaq	(%r14, %rax, 8), %rcx
	movsd	%xmm4, (%rcx)

	incl	%rax
	movq	40(%rsp), %rcx
	leaq	-2(%rcx), %rcx
	cmpq	%rcx, %rax
	jbe	.Lk_loop2

	incl	%rsi
	movq	40(%rsp), %rcx
	leaq	-2(%rcx), %rcx
	cmpq	%rcx, %rsi
	jbe	.Lj_loop2

	incl	%r9
	movq	40(%rsp), %rcx
	leaq	-2(%rcx), %rcx
	cmpq	%rcx, %r9
	jbe	.Li_loop2

	# Decrement tsteps
	decq	%r15
	jne	.Louter

	# Epilogue
	addq	$80, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

.LC0:
	.align 8
	.long	0x00000000
	.long	0x3FC00000

.LC1:
	.align 8
	.long	0x00000000
	.long	0x40000000

.LC2:
	.align 8
	.long	0x00000000
	.long	0x3FEE0000

	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
