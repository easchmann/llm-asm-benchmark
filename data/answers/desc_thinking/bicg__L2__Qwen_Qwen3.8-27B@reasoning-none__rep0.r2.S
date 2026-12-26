	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10

	# Save arguments
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp] = r (7th arg)
	# On entry, 7th arg r is at [rsp+0] (stack argument)
	# After 8 pushes (rbp, rbx, r12, r13, r14, r15, r11, r10), rsp decreased by 64
	# So original [rsp] (r) is now at [rsp+64]
	
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = s
	movq	%r8, %rbx		# rbx = q
	movq	%r9, %r11		# r11 = p
	movq	8*(%rsp+8), %r10	# r10 = r (7th arg, at original [rsp], now [rsp+64])

	# Actually, let me recalculate. On entry:
	# rdi, rsi, rdx, rcx, r8, r9 hold args 1-6
	# Arg 7 (r) is on the stack at [rsp]
	# After push %rbp: [rsp] = rbp, [rsp+8] = old rsp = r
	# After push %rbx: [rsp] = rbx, [rsp+8] = rbp, [rsp+16] = r
	# After push %r12: [rsp] = r12, [rsp+8] = rbx, [rsp+16] = rbp, [rsp+24] = r
	# After push %r13: [rsp] = r13, ..., [rsp+32] = r
	# After push %r14: [rsp] = r14, ..., [rsp+40] = r
	# After push %r15: [rsp] = r15, ..., [rsp+48] = r
	# After push %r11: [rsp] = r11, ..., [rsp+56] = r
	# After push %r10: [rsp] = r10, ..., [rsp+64] = r
	# So r is at [rsp+64]

	# Wait, I just did movq 8*(%rsp+8), which is wrong syntax. Let me redo.
	# The correct access is: movq 64(%rsp), %r10  -- but that's not valid either
	# In AT&T syntax: movq %rsp, then add, or use: movq 64(%rsp), %r10 -- actually this IS valid
	# The issue in the previous code was the syntax. Let me use:
	# movq 64(%rsp), %r10 -- this should work in AT&T syntax

	# Let me just reload it properly
	movq	64(%rsp), %r10	# r10 = r

	# ---- Compute s = A^T r ----
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], for j = 0..m-1

	movq	$0, %rax		# j = 0

.s_outer_j:
	cmpq	%r12, %rax
	jge	.s_done

	movq	$0, %rcx		# i = 0
	pxor	%xmm0, %xmm0	# acc = 0

.s_inner_i:
	cmpq	%r13, %rcx
	jge	.s_store_j

	# idx = i*m + j
	movq	%rcx, %rdx
	imulq	%r12, %rdx		# rdx = i*m
	addq	%rax, %rdx		# rdx = i*m + j

	movsd	(%r14,%rdx,8), %xmm1	# A[i*m+j]
	movsd	(%r10,%rcx,8), %xmm2	# r[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.s_inner_i

.s_store_j:
	movsd	%xmm0, (%r15,%rax,8)	# s[j] = acc

	incq	%rax
	jmp	.s_outer_j

.s_done:

	# ---- Compute q = A p ----
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], for i = 0..n-1

	movq	$0, %rax		# i = 0

.q_outer_i:
	cmpq	%r13, %rax
	jge	.q_done

	movq	$0, %rcx		# j = 0
	pxor	%xmm0, %xmm0	# acc = 0

.q_inner_j:
	cmpq	%r12, %rcx
	jge	.q_store_i

	# idx = i*m + j
	movq	%rax, %rdx
	imulq	%r12, %rdx		# rdx = i*m
	addq	%rcx, %rdx		# rdx = i*m + j

	movsd	(%r14,%rdx,8), %xmm1	# A[i*m+j]
	movsd	(%r11,%rcx,8), %xmm2	# p[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	jmp	.q_inner_j

.q_store_i:
	movsd	%xmm0, (%rbx,%rax,8)	# q[i] = acc

	incq	%rax
	jmp	.q_outer_i

.q_done:

	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
