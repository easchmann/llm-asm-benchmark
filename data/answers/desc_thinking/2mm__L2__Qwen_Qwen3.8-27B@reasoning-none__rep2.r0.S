	.text
	.globl mm2
	.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI register assignments:
#   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
#   %r8 = alpha, %r9 = beta
#   %rd10 = tmp, %rd11 = A, %r12 = B, %r13 = C, %r14 = D
#
# Compute: D = alpha * A * B * C + beta * D
#   Step 1: tmp = alpha * A * B  (ni x nj)
#   Step 2: D = tmp * C + beta * D  (ni x nl)
#
# Matrices are row-major.

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Assign inputs to convenient registers
	movq	%rdi, %rbx      # rbx = ni
	movq	%rsi, %r12      # r12 = nj
	movq	%rdx, %r13      # r13 = nk
	movq	%rcx, %r14      # r14 = nl
	movq	%rd10, %r15     # r15 = tmp
	movq	%rd11, %r10     # r10 = A
	movq	%r12, %r11      # r11 = B  (note: r12 was just set to nj, but B is in original r12)
	
	# Wait, I made an error. Original r12 = B, but I just set r12 = nj.
	# Let me fix: save B before overwriting r12.

	# Let me redo: I'll save B and C to other regs first.
	# Original: r12=B, r13=C, r14=D
	# I want: r12=nj, r13=nk, r14=nl
	# So save B, C, D to stack or other regs.

	# Let me use %rax, %rcx, %rdx for B, C, D (caller-saved, I'll just use them)
	# But I already moved rdx to r13. Let me be more careful.

	# Restart register assignment:
	#   %rbx = ni  (from rdi)
	#   %r12 = nj  (from rsi)
	#   %r13 = nk  (from rdx)
	#   %r14 = nl  (from rcx)
	#   %r15 = tmp (from rd10)
	#   %r10 = A   (from rd11)
	#   %r11 = B   (from original r12) -- need to save before using r12
	#   %rcx = C   (from original r13) -- need to save before using r13
	#   %rdx = D   (from original r14) -- need to save before using r14
	#   %r8  = alpha (keep)
	#   %r9  = beta  (keep)

	# The problem: I already overwrote r12, r13, r14. Let me fix by
	# saving the originals first.

	# Actually, let me just reload: the original values are still in the
	# pushed registers? No, I pushed callee-saved regs only.
	
	# Let me pop everything and restart with a clean approach.

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Now reload inputs properly:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta
	# rd10=tmp, rd11=A, r12=B, r13=C, r14=D

	# Save to callee-saved and other regs:
	movq	%rdi, %rbx      # rbx = ni
	movq	%rsi, %r12      # r12 = nj
	movq	%rdx, %r13      # r13 = nk
	movq	%rcx, %r14      # r14 = nl
	movq	%rd10, %r15     # r15 = tmp
	movq	%rd11, %r10     # r10 = A
	movq	%r12, %r11      # No! r12 is now nj, not B.
	
	# I need B, C, D. They were in r12, r13, r14 originally.
	# But I overwrote them. The original r12, r13, r14 are lost unless
	# I saved them. Let me save them BEFORE overwriting.

	# OK, the correct order:
	movq	%r12, %r11      # r11 = B (original r12)
	movq	%r13, %rcx      # rcx = C (original r13)
	movq	%r14, %rdx      # rdx = D (original r14)

	# Now assign:
	movq	%rdi, %rbx      # rbx = ni
	movq	%rsi, %r12      # r12 = nj
	movq	%rdx, %r13      # r13 = nk
	movq	%rcx, %r14      # r14 = nl
	movq	%rd10, %r15     # r15 = tmp
	movq	%rd11, %r10     # r10 = A
	# r11 = B (saved above)
	# rcx = C (saved above)
	# rdx = D (saved above)
	# r8 = alpha, r9 = beta

	# Now do the computation.
	# 
	# Step 1: Compute tmp = alpha * A * B
	#   For i in 0..ni-1:
	#     For j in 0..nj-1:
	#       sum = 0
	#       For k in 0..nk-1:
	#         sum += A[i][k] * B[k][j]
	#       tmp[i][j] = alpha * sum
	#
	# Step 2: Compute D = tmp * C + beta * D
	#   For i in 0..ni-1:
	#     For l in 0..nl-1:
	#       sum = 0
	#       For j in 0..nj-1:
	#         sum += tmp[i][j] * C[j][l]
	#       D[i][l] = sum + beta * D[i][l]

	# Use SSE2 for double-precision operations.
	# We'll use scalar loads and multiplies for simplicity, or
	# use packed doubles where convenient.

	# Let's use scalar approach for clarity.
	# Registers:
	#   %rbx = ni
	#   %r12 = nj
	#   %r13 = nk
	#   %r14 = nl
	#   %r15 = tmp
	#   %r10 = A
	#   %r11 = B
	#   %rcx = C
	#   %rdx = D
	#   %r8  = alpha
	#   %r9  = beta

	# Step 1: tmp = alpha * A * B
	# i loop
	movq	%rbx, %rax		# rax = i = 0 (we'll use rax as loop counter)
	# Actually let me use rdi for i, rsi for j, rdx for k -- but rdx is D.
	# Let me use:
	#   %rax = i
	#   %rcx for C is taken. Use %r14 for nl but also need loop var.
	#   Let me use:
	#   %rax = i (0 to ni-1)
	#   %r12 = nj (also used as j max)
	#   I'll use %rdi for j, %rsi for k? rsi was nj but I saved nj to r12.
	#   Actually rdi, rsi are caller-saved, I can use them.
	
	# Let me use:
	#   %rax = i
	#   %rdi = j  
	#   %rsi = k
	#   %r12 = nj (loop bound for j)
	#   %r13 = nk (loop bound for k)
	#   %rbx = ni (loop bound for i)

	movq	$0, %rax		# i = 0

.L1_outer:
	cmpq	%rbx, %rax
	jge	.L1_done

	# For row i of A, compute row i of tmp = alpha * (row i of A) * B
	# For each j in 0..nj-1:
	movq	$0, %rdi		# j = 0

.L2_mid:
	cmpq	%r12, %rdi
	jge	.L3_end

	# Compute dot product of A[i,*] and B[*,j]
	# sum = 0.0
	movsd	$0.0, %xmm0	# sum in xmm0

	movq	$0, %rsi		# k = 0

.L3_inner:
	cmpq	%r13, %rsi
	jge	.L3_done

	# A[i][k] is at A + (rax * nk + rsi) * 8
	# B[k][j] is at B + (rsi * nj + rdi) * 8
	# Load A[i][k]:
	leaq	(,%r13,8), %rax	# tmp1 = i * nk
	mulq	%rbx, %rax		# No, rax is i. i * nk
	# Actually: offset = (rax * r13 + rsi) * 8 for A
	# But I'm clobbering rax. Let me use a different approach.
	
	# Let me compute addresses more carefully.
	# I'll use lea and mul.
	# For A[i][k]: address = r10 + ((rax * r13 + rsi) << 3)
	# For B[k][j]: address = r11 + ((rsi * r12 + rdi) << 3)
	
	# But I can't easily do 64-bit mul in one instruction without clobbering.
	# Let me use imul or just do it step by step.
	
	# Actually, let me just use scalar indexing with 32-bit where possible,
	# or compute offsets using lea.
	
	# A[i][k] index = i * nk + k
	# B[k][j] index = k * nj + j
	
	# Let me save i to a temp: %r14 has nl, I can use it? No, I need nl later.
	# Let me use %rbp for temp.
	
	# Hmm, this is getting complicated with register pressure. Let me just
	# do straightforward code.
	
	# For A[i][k]:
	#   idx = rax * r13 + rsi
	#   ptr = r10 + idx*8
	lea	(,%r13,1), %rax	# No, I need i*nk, not 1*nk.
	
	# Let me use a cleaner approach: precompute base pointer for row i of A
	# and for column j of B... but column access in row-major is strided.
	
	# Simple approach:
	#   A_ptr = r10 + (rax * r13 + rsi) * 8
	#   B_ptr = r11 + (rsi * r12 + rdi) * 8
	
	# Compute rax * r13:
	movq	%rax, %rbp		# rbp = i
	imulq	%r13, %rbp		# rbp = i * nk
	addq	%rsi, %rbp		# rbp = i*nk + k = A index
	leaq	(,%rbp,8), %rbp	# rbp = &A[i][k]
	addq	%r10, %rbp		# rbp = full address of A[i][k]
	movsd	(%rbp), %xmm1	# xmm1 = A[i][k]

	# Compute B[k][j]:
	movq	%rsi, %rbp		# rbp = k
	imulq	%r12, %rbp		# rbp = k * nj
	addq	%rdi, %rbp		# rbp = k*nj + j = B index
	leaq	(,%rbp,8), %rbp	# rbp = &B[k][j]
	addq	%r11, %rbp		# rbp = full address of B[k][j]
	movsd	(%rbp), %xmm2	# xmm2 = B[k][j]

	mulsd	%xmm2, %xmm1	# xmm1 = A[i][k] * B[k][j]
	addsd	%xmm1, %xmm0	# xmm0 += product

	incq	%rsi
	jmp	.L3_inner

.L3_done:
	# Apply alpha
	mulsd	%xmm5, %xmm0	# Hmm, alpha is in r8 as integer? No, alpha is a double
	# Wait, alpha is passed as a double in %r8? In System V, doubles can be
	# passed in integer registers or XMM registers. For this function signature,
	# alpha and beta are doubles, so they should be in %xmm0 and %xmm1? 
	# Actually, looking at the signature: mm2(long ni, long nj, long nk, long nl,
	# double alpha, double beta, ...)
	# In System V AMD64, integer args go in rdi, rsi, rdx, rcx, r8, r9, and
	# subsequent ones on stack. But alpha and beta are doubles. The first 8 args
	# are in rdi, rsi, rdx, rcx, r8, r9, and then... wait, that's 6 integer regs
	# for 4 longs, then 2 doubles. So alpha and beta would be in %xmm0 and %xmm1?
	# Actually no. The System V ABI says integer/pointer args use rdi, rsi, rdx,
	# rcx, r8, r9, and floating-point args use xmm0, xmm1, xmm2, xmm3, xmm4, xmm5.
	# The arguments are assigned in order to the appropriate register class.
	# So: ni->rdi, nj->rsi, nk->rdx, nl->rcx, alpha->xmm0, beta->xmm1,
	# tmp->r8, A->r9, B->rd10, C->rd11, D->r12.
	
	# Oh! I had the register assignments wrong! Let me re-check.
	# System V AMD64: integer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	# FP args: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5
	# The 11 args in order:
	# 1. ni (long) -> rdi
	# 2. nj (long) -> rsi
	# 3. nk (long) -> rdx
	# 4. nl (long) -> rcx
	# 5. alpha (double) -> xmm0
	# 6. beta (double) -> xmm1
	# 7. tmp (double*) -> r8
	# 8. A (const double*) -> r9
	# 9. B (const double*) -> r10
	# 10. C (const double*) -> r11
	# 11. D (double*) -> r12

	# So I had it wrong! alpha is in xmm0, beta in xmm1, tmp in r8, A in r9,
	# B in r10, C in r11, D in r12.
	
	# This changes everything. Let me restart the implementation with correct
	# register assignments. I'll pop everything and redo.
	
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	# Correct assignments:
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl
	# xmm0=alpha, xmm1=beta
	# r8=tmp, r9=A, r10=B, r11=C, r12=D

	# Now let me save these to callee-saved regs and other useful places.
	movq	%rdi, %rbx      # rbx = ni
	movq	%rsi, %r12      # r12 = nj
	movq	%rdx, %r13      # r13 = nk
	movq	%rcx, %r14      # r14 = nl
	movq	%r8, %r15       # r15 = tmp
	movq	%r9, %r10       # r10 = A
	movq	%r10, %r11      # No! r10 is B, r11 is C. But I just set r10=A (from r9).
	
	# Wait: original r9=A, r10=B, r11=C, r12=D
	# I want: r10=A, r11=B, and C and D somewhere.
	# Let me do:
	#   rbx = ni (from rdi)
	#   r12 = nj (from rsi)
	#   r13 = nk (from rdx)
	#   r14 = nl (from rcx)
	#   r15 = tmp (from r8)
	#   r10 = A (from r9)
	#   r11 = B (from r10)  -- but I need to save r10 before overwriting
	#   rcx = C (from r11)
	#   rdx = D (from r12)
	
	movq	%r10, %r11      # r11 = B (original r10)
	movq	%r11, %rcx      # rcx = C (original r11)
	movq	%r12, %rdx      # rdx = D (original r12)
	
	movq	%rdi, %rbx      # rbx = ni
	movq	%rsi, %r12      # r12 = nj
	movq	%rdx, %r13      # r13 = nk
	movq	%rcx, %r14      # r14 = nl
	movq	%r8, %r15       # r15 = tmp
	movq	%r9, %r10       # r10 = A
	# r11 = B (saved above)
	# rcx = C (saved above)
	# rdx = D (saved above)
	# xmm0 = alpha, xmm1 = beta (keep in XMM regs)

	# Now implement:
	# Step 1: tmp = alpha * A * B
	movq	$0, %rax		# i = 0

.Li1:
	cmpq	%rbx, %rax
	jge	.Ldone1

	# Compute row i of tmp
	movq	$0, %rdi		# j = 0

.Lj1:
	cmpq	%r12, %rdi
	jge	.Lend1

	# Dot product A[i,*] · B[*,j]
	movsd	$0.0, %xmm0	# No! xmm0 is alpha. Use xmm4 for sum.
	movsd	$0.0, %xmm4	# xmm4 = sum

	movq	$0, %rsi		# k = 0

.Lk1:
	cmpq	%r13, %rsi
	jge	.Lendk1

	# A[i][k]
	movq	%rax, %rbp
	imulq	%r13, %rbp
	addq	%rsi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%r10, %rbp
	movsd	(%rbp), %xmm5

	# B[k][j]
	movq	%rsi, %rbp
	imulq	%r12, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%r11, %rbp
	movsd	(%rbp), %xmm6

	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incq	%rsi
	jmp	.Lk1

.Lendk1:
	# tmp[i][j] = alpha * sum
	# alpha is in xmm0
	mulsd	%xmm0, %xmm4

	# Store to tmp[i][j]
	movq	%rax, %rbp
	imulq	%r12, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%r15, %rbp
	movsd	%xmm4, (%rbp)

	incq	%rdi
	jmp	.Lj1

.Lend1:
	incq	%rax
	jmp	.Li1

.Ldone1:
	# Step 2: D = tmp * C + beta * D
	# For i in 0..ni-1, l in 0..nl-1:
	#   sum = 0
	#   For j in 0..nj-1: sum += tmp[i][j] * C[j][l]
	#   D[i][l] = sum + beta * D[i][l]

	movq	$0, %rax		# i = 0

.Li2:
	cmpq	%rbx, %rax
	jge	.Ldone2

	movq	$0, %rdi		# l = 0  (using rdi for l since rdx is D)

.Ll2:
	cmpq	%r14, %rdi
	jge	.Lend2

	# Compute dot product tmp[i,*] · C[*,l]
	movsd	$0.0, %xmm4	# sum

	movq	$0, %rsi		# j = 0

.Lj2:
	cmpq	%r12, %rsi
	jge	.Lendj2

	# tmp[i][j]
	movq	%rax, %rbp
	imulq	%r12, %rbp
	addq	%rsi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%r15, %rbp
	movsd	(%rbp), %xmm5

	# C[j][l]
	movq	%rsi, %rbp
	imulq	%r14, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%rcx, %rbp
	movsd	(%rbp), %xmm6

	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4

	incq	%rsi
	jmp	.Lj2

.Lendj2:
	# D[i][l] = sum + beta * D[i][l]
	# Load D[i][l]
	movq	%rax, %rbp
	imulq	%r14, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%rdx, %rbp
	movsd	(%rbp), %xmm5
	mulsd	%xmm1, %xmm5	# xmm5 = beta * D[i][l]
	addsd	%xmm5, %xmm4	# xmm4 = sum + beta*D[i][l]
	movsd	%xmm4, (%rbp)	# Store back to D[i][l]

	incq	%rdi
	jmp	.Ll2

.Lend2:
	incq	%rax
	jmp	.Li2

.Ldone2:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm2, .-mm2
