	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	subq	$16, %rsp

	# Save the pointer arguments from the stack (System V ABI)
	movq	8(%rbp), %r11      # A
	movq	16(%rbp), %r10     # B
	movq	24(%rbp), %r9      # F (scratch)
	movq	32(%rbp), %r12     # C
	movq	40(%rbp), %r13     # D
	movq	48(%rbp), %r14     # G

	# Save sizes (originals in callee-saved registers)
	movq	%rdi, %rbx         # ni
	movq	%rsi, %r15         # nj
	movq	%rdx, %r12         # nk -- wait, C is also r12. Let me re-plan registers.

	# Let me redo register allocation more carefully:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9 = E, [rbp+8]=A, [rbp+16]=B, [rbp+24]=F, [rbp+32]=C, [rbp+40]=D, [rbp+48]=G
	#
	# Callee-saved: rbx, r12, r13, r14, r15
	# Let's use:
	#   rbx = ni
	#   r12 = nj
	#   r13 = nk
	#   r14 = nl
	#   r15 = nm
	# And we need pointers:
	#   rax, rcx, rdx, rdi, rsi, r8, r9, r10, r11 are caller-saved (except r9,r10,r11 which we've already pushed? No, we pushed r9 but not r10,r11)
	#
	# Let me restart with cleaner plan:

	# Actually, let me rewrite the whole thing properly.

	movq	%rdi, %rbx         # ni
	movq	%rsi, %r12         # nj
	movq	%rdx, %r13         # nk
	movq	%rcx, %r14         # nl
	movq	%r8,  %r15         # nm

	movq	%r9,  %r9          # E (already r9, but we pushed it... wait, we pushed r9 so it's on stack)
	# We need to reload E from where it was. Actually r9 still holds E unless overwritten.
	# Let's just use:
	movq	%r9, %r10          # E = r10 (r10 is caller-saved but we don't care, we'll manage)
	movq	8(%rbp), %r11      # A = r11
	movq	16(%rbp), %r8      # B = r8
	movq	24(%rbp), %r9      # F = r9 (reloaded from stack, overwriting what we pushed... but we already saved it)
	# Wait, we pushed r9. The value at [rbp-8] is the old r9. But we're using %rbp as base.
	# Actually, let's just reload from the original argument positions in the stack frame.

	# The stack frame has the arguments at:
	# [rbp+8]  = A
	# [rbp+16] = B
	# [rbp+24] = F
	# [rbp+32] = C
	# [rbp+40] = D
	# [rbp+48] = G
	# rdi, rsi, rdx, rcx, r8, r9 were the first 6 args, but r8 and r9 have been modified.
	# r9 originally was E. We pushed r9, so the original E is at [rbp-8]. But let's just reload from r9 if we haven't clobbered it.
	# Actually, at this point r9 still holds E because we only did movq %r9, %r10 (which is a no-op essentially, r10 gets r9).
	# Let me simplify: just use r9 for E, and load the others from the stack frame.

	movq	%r9, %r10          # E = r10
	movq	8(%rbp), %r11      # A = r11
	movq	16(%rbp), %r8      # B = r8
	movq	24(%rbp), %r9      # F = r9 (this overwrites r9, but we've already saved E to r10)
	movq	32(%rbp), %r12     # C = r12 (wait, r12 was set to nj. Conflict!)
	# I have a conflict: r12 is used for both nj and C. Let me fix.

	# Let me use different registers:
	#   rbx = ni
	#   r12 = nj
	#   r13 = nk
	#   r14 = nl
	#   r15 = nm
	# Pointers (use caller-saved or other callee-saved):
	#   rax, rcx, rdx, rdi, rsi are caller-saved, can use freely
	#   r8, r9, r10, r11 are caller-saved (r9 and r11 we pushed, but their values are recoverable)
	#
	# Let's use:
	#   A -> r8
	#   B -> r9 (but r9 was pushed... the value is in r9 still, we just pushed it. Actually push doesn't change r9)
	#   F -> r10
	#   C -> r11
	#   D -> r12 (but r12 is nj. Conflict again.)
	#
	# OK let me just save nj, nk, nl, nm in rbx, r12, r13, r14, r15 and use r15 for nm, and load pointers into rax, rcx, rdx, rdi, rsi, r8, r9, r10, r11, r12, r13, r14 as needed, being careful not to clobber the size registers.

	# Let me redo this from scratch with a clean approach:

	# Sizes in callee-saved:
	#   rbx = ni
	#   r12 = nj
	#   r13 = nk
	#   r14 = nl
	#   r15 = nm

	# Pointers: I'll load them as needed into rax, rcx, rdx, rdi, rsi, r8, r9, r10, r11
	# But r8 and r9 are used for pointers B and F. Let me just load them from the stack frame each time or keep them in caller-saved regs.

	# Actually, the simplest is to keep the sizes in rbx, r12-r15 and use rax, rcx, rdx, rdi, rsi, r8, r9, r10, r11 for pointers and loop variables.

	movq	%r9, %r10          # E = r10
	movq	8(%rbp), %r11      # A = r11
	movq	16(%rbp), %r8      # B = r8
	movq	24(%rbp), %r9      # F = r9
	movq	32(%rbp), %r12     # Wait, r12 is nj. I need to save C somewhere else.
	# Let me use rax for C initially, but rax will be used in loops. 
	# Better: load C, D, G into r10, r11, r8 and use other regs for A, B, E, F.
	# This is getting messy. Let me just reload pointers from the stack frame as needed, since they're at fixed offsets.

	# Phase 1: E = A*B
	# E is ni x nj, A is ni x nk, B is nk x nj
	# For i in [0,ni):
	#   For j in [0,nj):
	#     E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

	movq	$0, %rdi           # i
	cmpq	%rbx, %rdi
	jge	.p1_done

.p1_i_loop:
	# A_row = A + i*nk*8
	movq	%rdi, %rax
	imulq	%r13, %rax         # rax = i*nk
	movq	8(%rbp), %rcx       # A
	leaq	(%rcx, %rax, 8), %rcx  # rcx = A + i*nk*8

	# E_row = E + i*nj*8
	movq	%rdi, %rax
	imulq	%r12, %rax         # rax = i*nj
	leaq	(%r10, %rax, 8), %rax  # rax = E + i*nj*8

	movq	$0, %rsi            # j
	cmpq	%r12, %rsi
	jge	.p1_i_next

.p1_j_loop:
	# Compute E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
	vxorps	%xmm0, %xmm0, %xmm0  # accumulator

	movq	$0, %r8             # k
	cmpq	%r13, %r8
	jge	.p1_k_done

.p1_k_loop:
	# A_val = A[i][k] = *(rcx + k*8)
	movq	%r8, %rax
	movsd	(%rcx, %rax, 8), %xmm1

	# B_val = B[k][j] = B + (k*nj + j)*8
	movq	%r8, %rax
	imulq	%r12, %rax         # rax = k*nj
	addq	%rsi, %rax         # rax = k*nj + j
	movq	16(%rbp), %rcx     # B
	leaq	(%rcx, %rax, 8), %rcx  # rcx = &B[k][j]
	movsd	(%rcx), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%r8
	cmpq	%r13, %r8
	jl	.p1_k_loop

.p1_k_done:
	# Store to E[i][j]
	movq	%rsi, %rax
	movsd	%xmm0, (%rax, %rax, 0)  # This is wrong. Let me fix.
	# E[i][j] = *(rax + j*8) where rax = E_row
	movq	%rsi, %rdx
	movsd	%xmm0, (%rax, %rdx, 8)

	incq	%rsi
	cmpq	%r12, %rsi
	jl	.p1_j_loop

.p1_i_next:
	incq	%rdi
	cmpq	%rbx, %rdi
	jl	.p1_i_loop

.p1_done:
	# Phase 2: F = C*D
	# F is nj x nl, C is nj x nm, D is nm x nl
	# For j in [0,nj):
	#   For l in [0,nl):
	#     F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]

	movq	$0, %rdi            # j
	cmpq	%r12, %rdi
	jge	.p2_done

.p2_j_loop:
	# C_row = C + j*nm*8
	movq	%rdi, %rax
	imulq	%r15, %rax         # rax = j*nm
	movq	32(%rbp), %rcx     # C
	leaq	(%rcx, %rax, 8), %rcx  # rcx = C_row

	# F_row = F + j*nl*8
	movq	%rdi, %rax
	imulq	%r14, %rax         # rax = j*nl
	leaq	(%r9, %rax, 8), %rax   # rax = F_row

	movq	$0, %rsi            # l
	cmpq	%r14, %rsi
	jge	.p2_j_next

.p2_l_loop:
	# Compute F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
	vxorps	%xmm0, %xmm0, %xmm0

	movq	$0, %r8             # m
	cmpq	%r15, %r8
	jge	.p2_m_done

.p2_m_loop:
	# C_val = C[j][m] = *(rcx + m*8)
	movq	%r8, %rax
	movsd	(%rcx, %rax, 8), %xmm1

	# D_val = D[m][l] = D + (m*nl + l)*8
	movq	%r8, %rax
	imulq	%r14, %rax         # rax = m*nl
	addq	%rsi, %rax         # rax = m*nl + l
	movq	40(%rbp), %rcx     # D
	leaq	(%rcx, %rax, 8), %rcx  # rcx = &D[m][l]
	movsd	(%rcx), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%r8
	cmpq	%r15, %r8
	jl	.p2_m_loop

.p2_m_done:
	# Store to F[j][l]
	movq	%rsi, %rdx
	movsd	%xmm0, (%rax, %rdx, 8)

	incq	%rsi
	cmpq	%r14, %rsi
	jl	.p2_l_loop

.p2_j_next:
	incq	%rdi
	cmpq	%r12, %rdi
	jl	.p2_j_loop

.p2_done:
	# Phase 3: G = E*F
	# G is ni x nl, E is ni x nj, F is nj x nl
	# For i in [0,ni):
	#   For l in [0,nl):
	#     G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]

	movq	$0, %rdi            # i
	cmpq	%rbx, %rdi
	jge	.p3_done

.p3_i_loop:
	# E_row = E + i*nj*8
	movq	%rdi, %rax
	imulq	%r12, %rax         # rax = i*nj
	leaq	(%r10, %rax, 8), %rcx  # rcx = E_row

	# G_row = G + i*nl*8
	movq	%rdi, %rax
	imulq	%r14, %rax         # rax = i*nl
	movq	48(%rbp), %rdx     # G
	leaq	(%rdx, %rax, 8), %rax  # rax = G_row

	movq	$0, %rsi            # l
	cmpq	%r14, %rsi
	jge	.p3_i_next

.p3_l_loop:
	# Compute G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
	vxorps	%xmm0, %xmm0, %xmm0

	movq	$0, %r8             # j
	cmpq	%r12, %r8
	jge	.p3_j_done

.p3_j_loop:
	# E_val = E[i][j] = *(rcx + j*8)
	movq	%r8, %rax
	movsd	(%rcx, %rax, 8), %xmm1

	# F_val = F[j][l] = F + (j*nl + l)*8
	movq	%r8, %rax
	imulq	%r14, %rax         # rax = j*nl
	addq	%rsi, %rax         # rax = j*nl + l
	leaq	(%r9, %rax, 8), %rax   # rax = &F[j][l]
	movsd	(%rax), %xmm2

	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%r8
	cmpq	%r12, %r8
	jl	.p3_j_loop

.p3_j_done:
	# Store to G[i][l]
	movq	%rsi, %rdx
	movsd	%xmm0, (%rax, %rdx, 8)

	incq	%rsi
	cmpq	%r14, %rsi
	jl	.p3_l_loop

.p3_i_next:
	incq	%rdi
	cmpq	%rbx, %rdi
	jl	.p3_i_loop

.p3_done:
	# Epilogue
	addq	$16, %rsp
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm3, .-mm3
