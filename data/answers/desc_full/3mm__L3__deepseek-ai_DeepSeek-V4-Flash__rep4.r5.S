	.globl mm3
	.text

mm3:
	# Save callee-saved registers
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Now rsp points to saved r15, stack args at rsp+48
	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = nm, r9 = E
	# Stack: 0(rsp+48)=A, 8(rsp+48)=B, 16(rsp+48)=F, 24(rsp+48)=C, 32(rsp+48)=D, 40(rsp+48)=G
	
	# Save registers more carefully
	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# nl
	movq	%r8, %rbx	# nm
	
	# Keep E pointer in a non-callee-saved location, use stack
	movq	%r9, 48(%rsp)	# save E (use stack location temporarily)
	
	# Step 1: Compute E = A*B
	# E is at stack 48(%rsp) - but that's where A was!
	# Let's re-read stack args into registers carefully
	
	# Load pointers
	movq	48(%rsp), %r8	# A
	movq	56(%rsp), %r9	# B
	movq	72(%rsp), %r10	# C
	movq	80(%rsp), %r11	# D
	movq	64(%rsp), %rax	# F
	movq	88(%rsp), %rcx	# G
	movq	%r8, 32(%rsp)	# save A
	movq	%r9, 40(%rsp)	# save B
	movq	%r10, 24(%rsp)	# save C
	movq	%r11, 16(%rsp)	# save D
	movq	%rax, 56(%rsp)	# save F
	movq	%rcx, 48(%rsp)	# save G
	
	# Now we have:
	# 0(rsp+48) = A, 8(rsp+48) = B, 16(rsp+48) = D, 24(rsp+48) = C
	# 32(rsp+48) = A saved, 40(rsp+48) = B saved
	# 48(rsp+48) = G, 56(rsp+48) = F
	
	# Actually, let's do this more simply. Keep E in a register that's not clobbered.
	# We'll use r10=original E, but need to be careful.
	
	# Let me restart with a cleaner approach:
	# First, save original args on stack
	movq	%rdi, (%rsp)	# ni (after pushes, rsp+0 is saved r15, but we can use it)
	# Actually since rsp points to saved r15, we need to use offsets
	
	# Simpler: just use registers. I'll store everything needed.
	# Use rbp, rbx, r12-r15 for sizes, and use stack for pointers.
	# But we already pushed rbp, so we can't use it for callee-saved.
	# Let's use it for E after saving original rbp in push.
	
	# Actually let me just be careful. After 6 pushes:
	# rsp+0 = saved r15, +8 = saved r14, +16 = saved r13, +24 = saved r12
	# rsp+32 = saved rbx, +40 = saved rbp
	# Stack args at rsp+48 onward
	
	# Store all pointers on stack for safety
	movq	%r9, 56(%rsp)	# put E in the F slot (we'll overwrite F later)
	# Actually E is at rsp+48 (original stack layout) = rdi is not at stack
	# Wait: original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack: 0->A, 8->B, 16->F, 24->C, 32->D, 40->G
	
	# Let me just save E properly:
	push	%rdi	# ni (now at rsp+0, after pushes, but we need to adjust)
	# No, this shifts things. Better to just use registers for sizes and use stack for pointers.
	
	# I'll use: r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
	# For E and other pointers, use stack slots.
	# Save E on stack at a known location.
	# After 6 pushes, rsp+48 points to A.
	# Let's just use rbp as temporary but we already pushed it.
	
	# Simplest: use rbp to hold E but we must restore it.
	# We already pushed rbp, so we can use rbp.
	movq	%r9, %rbp	# E
	
	# Now compute E = A*B
	# A at 48(%rsp), B at 56(%rsp)
	
	# Zero E
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	xorps	%xmm0, %xmm0
	movq	%rbp, %rdi
	rep stosq
	
	# Compute E = A*B
	xorl	%r8d, %r8d	# i
.L_loop1_outer_i:
	xorl	%r9d, %r9d	# j
.L_loop1_inner_j:
	xorps	%xmm0, %xmm0
	
	# Load B pointer
	movq	56(%rsp), %rdx	# B
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# &B[j]
	
	# Load A pointer
	movq	48(%rsp), %rax	# A
	movq	%r8, %rcx
	imulq	%r14, %rcx	# i*nk
	imulq	$8, %rcx
	addq	%rcx, %rax	# &A[i][0]
	
	xorl	%r10d, %r10d	# k
.L_loop1_k:
	movsd	(%rax,%r10,8), %xmm1	# A[i][k]
	movsd	(%rdx,%r10,8), %xmm2	# B[k][j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%r14, %r10
	jl	.L_loop1_k
	
	# Store E[i][j]
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%r9, %rax
	movsd	%xmm0, (%rbp,%rax,8)
	
	incq	%r9
	cmpq	%r13, %r9
	jl	.L_loop1_inner_j
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_loop1_outer_i
	
	# Step 2: Compute F = C*D
	# F is at 64(%rsp)
	
	# Zero F
	movq	64(%rsp), %rdi	# F
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	xorps	%xmm0, %xmm0
	rep stosq
	
	# Compute F = C*D
	xorl	%r8d, %r8d	# i (0..nj-1)
.L_loop2_outer_i:
	xorl	%r9d, %r9d	# j (0..nl-1)
.L_loop2_inner_j:
	xorps	%xmm0, %xmm0
	
	# Load D pointer
	movq	80(%rsp), %rdx	# D
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# &D[j]
	
	# Load C pointer
	movq	72(%rsp), %rax	# C
	movq	%r8, %rcx
	imulq	%rbx, %rcx	# i*nm
	imulq	$8, %rcx
	addq	%rcx, %rax	# &C[i][0]
	
	xorl	%r10d, %r10d	# k
.L_loop2_k:
	movsd	(%rax,%r10,8), %xmm1	# C[i][k]
	movsd	(%rdx,%r10,8), %xmm2	# D[k][j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%rbx, %r10
	jl	.L_loop2_k
	
	# Store F[i][j]
	movq	64(%rsp), %rcx	# F
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r9, %rax
	movsd	%xmm0, (%rcx,%rax,8)
	
	incq	%r9
	cmpq	%r15, %r9
	jl	.L_loop2_inner_j
	incq	%r8
	cmpq	%r13, %r8
	jl	.L_loop2_outer_i
	
	# Step 3: Compute G = E*F
	# G is at 88(%rsp)
	
	xorl	%r8d, %r8d	# i (0..ni-1)
.L_loop3_outer_i:
	xorl	%r9d, %r9d	# j (0..nl-1)
.L_loop3_inner_j:
	xorps	%xmm0, %xmm0
	
	# Load F pointer
	movq	64(%rsp), %rdx	# F
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# &F[j]
	
	# Load E pointer
	movq	%rbp, %rax	# E
	movq	%r8, %rcx
	imulq	%r13, %rcx	# i*nj
	imulq	$8, %rcx
	addq	%rcx, %rax	# &E[i][0]
	
	xorl	%r10d, %r10d	# k
.L_loop3_k:
	movsd	(%rax,%r10,8), %xmm1	# E[i][k]
	movsd	(%rdx,%r10,8), %xmm2	# F[k][j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%r13, %r10
	jl	.L_loop3_k
	
	# Store G[i][j]
	movq	88(%rsp), %rcx	# G
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r9, %rax
	movsd	%xmm0, (%rcx,%rax,8)
	
	incq	%r9
	cmpq	%r15, %r9
	jl	.L_loop3_inner_j
	incq	%r8
	cmpq	%r12, %r8
	jl	.L_loop3_outer_i
	
	# Restore registers and return
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
