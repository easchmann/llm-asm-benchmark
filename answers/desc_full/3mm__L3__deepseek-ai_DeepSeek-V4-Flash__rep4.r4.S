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
	
	# Save registers
	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# nl
	movq	%r8, %rbx	# nm
	movq	%r9, %rbp	# E
	
	# Helper macros/offsets for stack args
	# After 6 pushes, stack args at rsp+48
	# A at 48(%rsp), B at 56(%rsp), F at 64(%rsp), C at 72(%rsp), D at 80(%rsp), G at 88(%rsp)
	
	# Step 1: Zero E = A*B
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	movq	%rbp, %rdi
	xorps	%xmm0, %xmm0
	# Use rep stosq for 8-byte stores (doubles)
	rep stosq
	
	# Step 1: Compute E = A*B
	xorl	%r8d, %r8d	# i
.L_loop1_outer_i:
	xorl	%r9d, %r9d	# j
.L_loop1_inner_j:
	xorps	%xmm0, %xmm0	# sum = 0
	
	# Load B pointer: B[j]
	movq	56(%rsp), %rdx	# B
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# rdx = &B[j]
	
	# Load A pointer: A[i]
	movq	48(%rsp), %rax	# A
	movq	%r8, %rcx
	imulq	%r14, %rcx	# i*nk
	imulq	$8, %rcx
	addq	%rcx, %rax	# rax = &A[i][0]
	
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
	
	# Step 2: Zero F = C*D  (nj x nl)
	movq	64(%rsp), %rdi	# F
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	xorps	%xmm0, %xmm0
	rep stosq
	
	# Step 2: Compute F = C*D
	xorl	%r8d, %r8d	# i (0..nj-1)
.L_loop2_outer_i:
	xorl	%r9d, %r9d	# j (0..nl-1)
.L_loop2_inner_j:
	xorps	%xmm0, %xmm0	# sum = 0
	
	# Load D pointer: D[j]
	movq	80(%rsp), %rdx	# D
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# rdx = &D[j]
	
	# Load C pointer: C[i]
	movq	72(%rsp), %rax	# C
	movq	%r8, %rcx
	imulq	%rbx, %rcx	# i*nm
	imulq	$8, %rcx
	addq	%rcx, %rax	# rax = &C[i][0]
	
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
	
	# Step 3: Compute G = E*F  (ni x nl)
	movq	88(%rsp), %rax	# G
	movq	%rax, 40(%rsp)	# store G locally
	
	xorl	%r8d, %r8d	# i (0..ni-1)
.L_loop3_outer_i:
	xorl	%r9d, %r9d	# j (0..nl-1)
.L_loop3_inner_j:
	xorps	%xmm0, %xmm0	# sum = 0
	
	# Load F pointer: F[j]
	movq	64(%rsp), %rdx	# F
	movq	%r9, %rax
	imulq	$8, %rax
	addq	%rax, %rdx	# rdx = &F[j]
	
	# Load E pointer: E[i]
	movq	%rbp, %rax	# E
	movq	%r8, %rcx
	imulq	%r13, %rcx	# i*nj
	imulq	$8, %rcx
	addq	%rcx, %rax	# rax = &E[i][0]
	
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
	movq	40(%rsp), %rcx	# G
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
