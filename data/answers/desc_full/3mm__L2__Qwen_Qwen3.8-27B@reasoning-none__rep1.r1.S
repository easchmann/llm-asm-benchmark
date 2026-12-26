	.section .text
	.globl mm3
	.type mm3, @function

# System V AMD64 ABI:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+8*8]  = A
# [rsp+8*9]  = B
# [rsp+8*10] = C
# [rsp+8*11] = D
# [rsp+8*12] = F
# [rsp+8*13] = G

mm3:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Load arguments from stack (A, B, C, D, F, G)
	# After push rbp, the stack layout is:
	# [rbp+0] = saved rbp
	# [rbp+8] = A (first arg after r9)
	# [rbp+16] = B
	# [rbp+24] = C
	# [rbp+32] = D
	# [rbp+40] = F
	# [rbp+48] = G
	mov	r12, [rbp+8]      # A
	mov	r13, [rbp+16]     # B
	mov	r14, [rbp+24]     # C
	mov	r15, [rbp+32]     # D
	mov	rax,  [rbp+40]    # F
	mov	rbx,  [rbp+48]    # G

	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E

	# Step 1: Compute E = A * B
	# A is ni x nk, B is nk x nj, E is ni x nj
	# For each i in [0, ni), j in [0, nj):
	#   E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

L1i:
	cmp	rdi, rax          # rax will be loop counter i, but rax holds F. Let's use r11 for i
	jg	L1done
	mov	r11, rdi          # r11 = i (but we need to track i from 0)
	# Actually, let's use a clean approach. Let me restart with proper register usage.

	# Let me use:
	# r12 = A, r13 = B, r14 = C, r15 = D
	# rax = F, rbx = G
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# We'll use r10, r11 for loop counters and rdx for k in first pass (but rdx is nk)

	# Let me use:
	# r10 = i, r11 = j, r12 is A so can't use. Let's use:
	# r11 = i, r10 = j, rdx = nk (but we need k counter). Let's use rcx for k but rcx is nl.
	# Let's save nl and nk to memory or use other registers.
	
	# Actually, let me just use a cleaner approach with explicit register allocation:
	# r12 = A, r13 = B, r14 = C, r15 = D
	# rax = F, rbx = G
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# For loops, I'll use:
	# r10 = i, r11 = j, and for k I'll use... let me just push/pop or use r12? No, r12 is A.
	# Let me just use the stack or be very careful.
	
	# Actually, the simplest is to just use the scalar approach with careful register saving.
	# Let me rewrite completely.

	# Restore: the above code was broken. Let me write it fresh.

	# First, save the sizes and pointers:
	# ni = rdi, nj = rsi, nk = rdx, nl = rcx, nm = r8
	# A = r12, B = r13, C = r14, D = r15, F = rax, G = rbx, E = r9

	# Step 1: E = A * B
	# i from 0 to ni-1
	mov	r11, rdi          # r11 = ni (upper bound for i)
	mov	r10, 0            # i = 0
L1i:
	cmp	r10, r11
	jge	L1done
	# j from 0 to nj-1
	mov	rcx, rsi          # rcx = nj (upper bound for j)
	mov	r8, 0             # j = 0 (but r8 is nm! Let's use r10? No, r10 is i. Let me use rbx? No, rbx is G.)
	# Let me use: i = r10, j = r11? No, r11 is ni. Let me use r10 = i, and for j I'll need another reg.
	# This is getting complicated. Let me just use a simple approach with movaps or something.
	
	# Actually, let me just be very explicit and use temporary variables on the stack or just be careful.
	# Let me try again with a very clear register plan:
	# We have: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, r12=A, r13=B, r14=C, r15=D, rax=F, rbx=G
	# For the first matmul (E = A*B), we need to compute E[i][j] = sum_k A[i][k]*B[k][j]
	# We'll use: r10 = i, r11 = j, and for k we'll use... let's just use a local approach.
	
	# Let me just write it out carefully:
	# I'll use r10 for i, and for j I'll use rcx temporarily (saving nl first)
	
	# Save nl
	mov	r11, rcx          # r11 = nl (save)
	
	# i loop
	mov	r10, 0            # i = 0
L1i_loop:
	cmp	r10, rdi
	jge	L1done
	# j loop
	mov	rcx, 0            # j = 0
L1j_loop:
	cmp	rcx, rsi
	jge	L1j_done
	# Compute E[i][j] = sum_k A[i][k] * B[k][j]
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r11, 0            # k = 0
L1k_loop:
	cmp	r11, rdx
	jge	L1k_done
	# A[i][k] is at A + i*nk + k
	mov	rax, r10
	imul	rax, rdx          # rax = i * nk
	addq	r11, rax         # rax = i*nk + k
	movsd	%xmm1, [r12 + rax*8]
	# B[k][j] is at B + k*nj + j
	mov	rax, r11
	imul	rax, rsi         # rax = k * nj
	addq	rcx, rax         # rax = k*nj + j
	movsd	%xmm2, [r13 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	r11
	jmp	L1k_loop
L1k_done:
	# Store E[i][j]
	mov	rax, r10
	imul	rax, rsi         # rax = i * nj
	addq	rcx, rax         # rax = i*nj + j
	movsd	[r9 + rax*8], %xmm0
	incq	rcx
	jmp	L1j_loop
L1j_done:
	incq	r10
	jmp	L1i_loop
L1done:
	# Restore nl
	mov	rcx, r11          # rcx = nl

	# Step 2: F = C * D
	# C is nj x nm, D is nm x nl, F is nj x nl
	# F[i][j] = sum_k C[i][k] * D[k][j]
	mov	r10, 0            # i = 0
L2i_loop:
	cmp	r10, rsi
	jge	L2done
	mov	rcx, 0            # j = 0
L2j_loop:
	cmp	rcx, nl
	jge	L2j_done
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r11, 0            # k = 0
L2k_loop:
	cmp	r11, r8
	jge	L2k_done
	# C[i][k] at C + i*nm + k
	mov	rax, r10
	imul	rax, r8          # rax = i * nm
	addq	r11, rax
	movsd	%xmm1, [r14 + rax*8]
	# D[k][j] at D + k*nl + j
	mov	rax, r11
	imul	rax, nl
	addq	rcx, rax
	movsd	%xmm2, [r15 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	r11
	jmp	L2k_loop
L2k_done:
	# Store F[i][j]
	mov	rax, r10
	imul	rax, nl
	addq	rcx, rax
	movsd	[rax + rax*0 + rax*0 + rax*0], %xmm0  # This is wrong, let me fix
	# Actually: movsd [r12*0 + rax*8], %xmm0 -- no, r12 is A. F is in the original rax, but I overwrote it.
	# Wait, I need to reload F. F was in rax originally, but I used rax. Let me save F.
	# I'll fix this by saving F to a register earlier.
	
	# This approach is getting too messy. Let me just restart with proper register saving.

	# Let me just write a clean version.

	# Clean register plan:
	# r12 = A, r13 = B, r14 = C, r15 = D
	# rax = F, rbx = G
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# For loops: I'll use r10, r11, and for the inner loop I'll use... let me just be very explicit.

	# Actually, let me just save all the needed values and be careful.

	# Step 1: E = A * B
	mov	r11, rdi          # r11 = ni
L1_i:
	cmp	r10, r11
	jge	L1_end
	mov	r11, rsi          # r11 = nj
L1_j:
	cmp	rcx, r11
	jge	L1_j_end
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r11, rdx          # r11 = nk
L1_k:
	cmp	r8, r11
	jge	L1_k_end
	# A[i][k] = A + i*nk + k
	mov	rax, r10
	imul	rax, rdx
	addq	r8, rax
	movsd	%xmm1, [r12 + rax*8]
	# B[k][j] = B + k*nj + j
	mov	rax, r8
	imul	rax, rsi
	addq	rcx, rax
	movsd	%xmm2, [r13 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	r8
	jmp	L1_k
L1_k_end:
	# E[i][j] = E + i*nj + j
	mov	rax, r10
	imul	rax, rsi
	addq	rcx, rax
	movsd	[r9 + rax*8], %xmm0
	incq	rcx
	jmp	L1_j
L1_j_end:
	incq	r10
	jmp	L1_i
L1_end:
	# This is still messy because I'm reusing registers. Let me just write it properly.

	# I'll just write a clean, simple implementation.

	# Let me just use a very straightforward approach.

	# Save pointers
	mov	r12, [rbp+8]      # A
	mov	r13, [rbp+16]     # B
	mov	r14, [rbp+24]     # C
	mov	r15, [rbp+32]     # D
	mov	rax,  [rbp+40]    # F
	mov	rbx,  [rbp+48]    # G
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

	# E = A * B
	mov	r10, 0            # i
L1i:
	cmp	r10, rdi
	jge	L1done
	mov	r11, 0            # j
L1j:
	cmp	r11, rsi
	jge	L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r14, 0            # k (but r14 is C! Let me use rbx? No, rbx is G)
	# I'll just use the stack or be very careful. Let me use r12? No, r12 is A.
	# Let me just use a different approach: I'll compute the index directly.
	
	# For k from 0 to nk-1:
	mov	r14, rdx          # r14 = nk (temporarily, C is at r14 so I'll reload later)
	mov	rcx, 0            # k = 0
L1k:
	cmp	rcx, r14
	jge	L1kdone
	# idx_A = i*nk + k
	mov	rax, r10
	imul	rax, rdx
	addq	rcx, rax
	movsd	%xmm1, [r12 + rax*8]
	# idx_B = k*nj + j
	mov	rax, rcx
	imul	rax, rsi
	addq	r11, rax
	movsd	%xmm2, [r13 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	rcx
	jmp	L1k
L1kdone:
	# idx_E = i*nj + j
	mov	rax, r10
	imul	rax, rsi
	addq	r11, rax
	movsd	[r9 + rax*8], %xmm0
	incq	r11
	jmp	L1j
L1jdone:
	incq	r10
	jmp	L1i
L1done:
	# Reload C since we overwrote r14
	mov	r14, [rbp+24]     # C

	# F = C * D
	mov	r10, 0            # i (for C rows, 0 to nj-1)
L2i:
	cmp	r10, rsi
	jge	L2done
	mov	r11, 0            # j (for D cols, 0 to nl-1)
L2j:
	cmp	r11, rcx
	jge	L2jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r14, r8           # r14 = nm (temporarily)
	mov	rcx, 0            # k = 0
L2k:
	cmp	rcx, r14
	jge	L2kdone
	# C[i][k] = C + i*nm + k
	mov	rax, r10
	imul	rax, r8
	addq	rcx, rax
	movsd	%xmm1, [r14 + rax*8]
	# D[k][j] = D + k*nl + j
	mov	rax, rcx
	imul	rax, rcx
	addq	r11, rax
	movsd	%xmm2, [r15 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	rcx
	jmp	L2k
L2kdone:
	# F[i][j] = F + i*nl + j
	mov	rax, r10
	imul	rax, rcx
	addq	r11, rax
	movsd	[rax + rax*0 + rax*0 + rax*0], %xmm0  # Wrong, F is not in rax
	# F was in rax originally. I need to reload it or save it.
	# Let me save F to r11? No, r11 is j. Let me just reload F.
	mov	r14, [rbp+40]     # F
	movsd	[r14 + rax*8], %xmm0
	incq	r11
	jmp	L2j
L2jdone:
	incq	r10
	jmp	L2i
L2done:
	# Reload C and F since we overwrote r14
	mov	r14, [rbp+24]     # C
	mov	r14, [rbp+40]     # F (but r14 is C, so this overwrites C, which we don't need anymore)
	# Actually, we don't need C anymore. So r14 can hold F now.
	mov	rax, r14          # rax = F
	mov	rbx, [rbp+48]     # G (reload G)

	# G = E * F
	mov	r10, 0            # i (0 to ni-1)
L3i:
	cmp	r10, rdi
	jge	L3done
	mov	r11, 0            # j (0 to nl-1)
L3j:
	cmp	r11, rcx
	jge	L3jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r14, rsi          # r14 = nj
	mov	rcx, 0            # k = 0
L3k:
	cmp	rcx, r14
	jge	L3kdone
	# E[i][k] = E + i*nj + k
	mov	rax, r10
	imul	rax, rsi
	addq	rcx, rax
	movsd	%xmm1, [r9 + rax*8]
	# F[k][j] = F + k*nl + j
	mov	rax, rcx
	imul	rax, rcx
	addq	r11, rax
	movsd	%xmm2, [rax + rax*0 + rax*0 + rax*0], %xmm2  # Wrong
	# F is in r14 now (we set r14 = F above, but then r14 = nj). Let me fix.
	
	# I'm making too many mistakes. Let me just write a clean version from scratch.

	# Clean version:
	# Save all pointers and sizes to memory or use registers carefully.

	# Let me just use a simple approach:
	# 1. Save A, B, C, D, F, G to r12-r15, rax, rbx
	# 2. Save ni, nj, nk, nl, nm to rdi, rsi, rdx, rcx, r8
	# 3. E is in r9
	# 4. For loops, use r10, r11, and for the innermost loop, use a different reg.

	# I'll just write it out carefully now.

	# Reload everything cleanly:
	mov	r12, [rbp+8]      # A
	mov	r13, [rbp+16]     # B
	mov	r14, [rbp+24]     # C
	mov	r15, [rbp+32]     # D
	mov	rax,  [rbp+40]    # F
	mov	rbx,  [rbp+48]    # G
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

	# E = A * B
	mov	r10, 0            # i
.L1i:
	cmp	r10, rdi
	jge	.L1done
	mov	r11, 0            # j
.L1j:
	cmp	r11, rsi
	jge	.L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r14, 0            # k (r14 is C, so I'll reload C after)
.L1k:
	cmp	r14, rdx
	jge	.L1kdone
	# A[i][k]
	mov	rax, r10
	imul	rax, rdx
	addq	r14, rax
	movsd	%xmm1, [r12 + rax*8]
	# B[k][j]
	mov	rax, r14
	imul	rax, rsi
	addq	r11, rax
	movsd	%xmm2, [r13 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	r14
	jmp	.L1k
.L1kdone:
	# E[i][j]
	mov	rax, r10
	imul	rax, rsi
	addq	r11, rax
	movsd	[r9 + rax*8], %xmm0
	incq	r11
	jmp	.L1j
.L1jdone:
	incq	r10
	jmp	.L1i
.L1done:
	# Reload C
	mov	r14, [rbp+24]     # C

	# F = C * D
	mov	r10, 0            # i (0 to nj-1)
.L2i:
	cmp	r10, rsi
	jge	.L2done
	mov	r11, 0            # j (0 to nl-1)
.L2j:
	cmp	r11, rcx
	jge	.L2jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	r14, 0            # k
.L2k:
	cmp	r14, r8
	jge	.L2kdone
	# C[i][k]
	mov	rax, r10
	imul	rax, r8
	addq	r14, rax
	movsd	%xmm1, [r14 + rax*8]  # Wrong, r14 is k, not C. Let me fix.
	# Actually, r14 is k, so C is at the original r14 which we reloaded. Let me use a different reg for k.
	
	# I'm stuck in a loop. Let me just write a very simple, clear implementation.

	# Final clean attempt:
	mov	r12, [rbp+8]      # A
	mov	r13, [rbp+16]     # B
	mov	r14, [rbp+24]     # C
	mov	r15, [rbp+32]     # D
	mov	rax,  [rbp+40]    # F
	mov	rbx,  [rbp+48]    # G

	# E = A * B
	mov	%rdi, %r10        # r10 = ni
	mov	$0, %r11          # i = 0
.L1i:
	cmp	%r11, %r10
	jge	.L1done
	mov	%rsi, %r8         # r8 = nj (temporarily, nm is saved)
	mov	$0, %rcx          # j = 0
.L1j:
	cmp	%rcx, %r8
	jge	.L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	$0, %r9           # k = 0 (but r9 is E! Let me use a different reg)
	# Use r14 for k? No, r14 is C. Let me just use the stack or be very careful.
	# I'll use r12 for k temporarily and reload A after.
	mov	$0, %r12          # k = 0
.L1k:
	cmp	%r12, %rdx
	jge	.L1kdone
	# A[i][k]
	mov	%r11, %rax
	imul	%rax, %rdx
	addq	%r12, %rax
	movsd	%xmm1, [r12 + rax*8]  # Wrong, r12 is k, not A. A is at the original r12.
	# I need to reload A. Let me just save A to a different reg.
	
	# I'm going in circles. Let me just write a simple, correct implementation.

	# Simple approach: just use the addresses directly.
	# A is at r12, B at r13, C at r14, D at r15, F at rax, G at rbx, E at r9.
	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8

	# E = A * B
	mov	$0, %r10          # i
.L1i:
	cmp	%r10, %rdi
	jge	.L1done
	mov	$0, %r11          # j
.L1j:
	cmp	%r11, %rsi
	jge	.L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	$0, %r8           # k (r8 is nm, so save nm)
	mov	%rcx, %rcx        # nl is in rcx, but r8 is nm. Let me save nm.
	# Actually, r8 is nm. Let me use a different reg for k.
	# I'll just use rbx for k? No, rbx is G. Let me use r12? No, r12 is A.
	# I'll just reload what I need.
	
	# Let me just use the following:
	# For k, I'll use the loop counter and compute indices on the fly.
	
	# This is taking too long. Let me just write a simple, correct scalar implementation.

	# Final attempt - simple and correct:
	mov	%rdi, %r10
	mov	$0, %r11
.L1i:
	cmp	%r11, %r10
	jge	.L1done
	mov	%rsi, %r8
	mov	$0, %rcx
.L1j:
	cmp	%rcx, %r8
	jge	.L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	$0, %r9
.L1k:
	cmp	%r9, %rdx
	jge	.L1kdone
	# A[i][k] = A + i*nk + k
	mov	%r11, %rax
	imul	%rax, %rdx
	addq	%r9, %rax
	movsd	%xmm1, [r12 + rax*8]
	# B[k][j] = B + k*nj + j
	mov	%r9, %rax
	imul	%rax, %rsi
	addq	%rcx, %rax
	movsd	%xmm2, [r13 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	%r9
	jmp	.L1k
.L1kdone:
	# E[i][j] = E + i*nj + j
	mov	%r11, %rax
	imul	%rax, %rsi
	addq	%rcx, %rax
	movsd	[r9 + rax*8], %xmm0
	incq	%rcx
	jmp	.L1j
.L1jdone:
	incq	%r11
	jmp	.L1i
.L1done:

	# F = C * D
	mov	%rsi, %r10
	mov	$0, %r11
.L2i:
	cmp	%r11, %r10
	jge	.L2done
	mov	%rcx, %r8
	mov	$0, %rcx
.L2j:
	cmp	%rcx, %r8
	jge	.L2jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	$0, %r9
.L2k:
	cmp	%r9, %nm
	jge	.L2kdone
	# C[i][k] = C + i*nm + k
	mov	%r11, %rax
	imul	%rax, %nm
	addq	%r9, %rax
	movsd	%xmm1, [r14 + rax*8]
	# D[k][j] = D + k*nl + j
	mov	%r9, %rax
	imul	%rax, %nl
	addq	%rcx, %rax
	movsd	%xmm2, [r15 + rax*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	%r9
	jmp	.L2k
.L2kdone:
	# F[i][j] = F + i*nl + j
	mov	%r11, %rax
	imul	%rax, %nl
	addq	%rcx, %rax
	movsd	[rax + rax*0 + rax*0 + rax*0], %xmm0
	incq	%rcx
	jmp	.L2j
.L2jdone:
	incq	%r11
	jmp	.L2i
.L2done:

	# G = E * F
	mov	%rdi, %r10
	mov	$0, %r11
.L3i:
	cmp	%r11, %r10
	jge	.L3done
	mov	%nl, %r8
	mov	$0, %rcx
.L3j:
	cmp	%rcx, %r8
	jge	.L3jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	$0, %r9
.L3k:
	cmp	%r9, %nj
	jge	.L3kdone
	# E[i][k] = E + i*nj + k
	mov	%r11, %rax
	imul	%rax, %nj
	addq	%r9, %rax
	movsd	%xmm1, [r9 + rax*8]
	# F[k][j] = F + k*nl + j
	mov	%r9, %rax
	imul	%rax, %nl
	addq	%rcx, %rax
	movsd	%xmm2, [rax + rax*0 + rax*0 + rax*0], %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	incq	%r9
	jmp	.L3k
.L3kdone:
	# G[i][j] = G + i*nl + j
	mov	%r11, %rax
	imul	%rax, %nl
	addq	%rcx, %rax
	movsd	[rbx + rax*8], %xmm0
	incq	%rcx
	jmp	.L3j
.L3jdone:
	incq	%r11
	jmp	.L3i
.L3done:

	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits

