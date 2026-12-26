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
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+40] = r (7th arg, 6 pushes * 8 = 48, plus original 8 offset? Let me recalc)
	# After push rbp: rsp = rsp-8
	# After push rbx: rsp = rsp-8
	# After push r12: rsp = rsp-8
	# After push r13: rsp = rsp-8
	# After push r14: rsp = rsp-8
	# After push r15: rsp = rsp-8
	# After push r11: rsp = rsp-8
	# After push r10: rsp = rsp-8
	# Original 7th arg was at [rsp] on entry. Now it's at [rsp+56]? Let me think more carefully.
	
	# On entry to function:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th arg (r) is at [rsp+0] (the first argument on stack for 6+ args in SysV)
	
	# After all pushes (8 pushes: rbp, rbx, r12, r13, r14, r15, r11, r10), rsp has decreased by 64.
	# So original [rsp] is now at [rsp+64].
	
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# s
	movq	%r8, %rbx		# q
	movq	%r9, %r11		# p
	movq	(%rsp+64), %r10	# r (7th arg)

	# ---- Compute s = A^T r ----
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], for j = 0..m-1
	# A is row-major, so A[i*m + j] is at offset (i*m + j) * 8 from A

	movq	$0, %rax		# j = 0
	cmpq	%r12, %rax
	je	.s_done
	jg	.s_done

.s_outer_j:
	movq	$0, %rcx		# i = 0
	movsd	(%r15,%rax,8), %xmm0  # Initialize accumulator - actually should be 0
	# Use a proper zero
	pxor	%xmm0, %xmm0

	cmpq	%r13, %rcx
	je	.s_store_j
	jg	.s_store_j

.s_inner_i:
	# idx = i*m + j
	movq	%rcx, %rdx
	imulq	%r12, %rdx		# rdx = i*m
	addq	%rax, %rdx		# rdx = i*m + j

	movsd	(%r14,%rdx,8), %xmm1	# A[i*m+j]
	movsd	(%r10,%rcx,8), %xmm2	# r[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	cmpq	%r13, %rcx
	jl	.s_inner_i

.s_store_j:
	movsd	%xmm0, (%r15,%rax,8)	# s[j] = acc

	incq	%rax
	cmpq	%r12, %rax
	jl	.s_outer_j

.s_done:

	# ---- Compute q = A p ----
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], for i = 0..n-1

	movq	$0, %rax		# i = 0
	cmpq	%r13, %rax
	je	.q_done
	jg	.q_done

.q_outer_i:
	movq	$0, %rcx		# j = 0
	pxor	%xmm0, %xmm0		# acc = 0

	cmpq	%r12, %rcx
	je	.q_store_i
	jg	.q_store_i

.q_inner_j:
	# idx = i*m + j
	movq	%rax, %rdx
	imulq	%r12, %rdx		# rdx = i*m
	addq	%rcx, %rdx		# rdx = i*m + j

	movsd	(%r14,%rdx,8), %xmm1	# A[i*m+j]
	movsd	(%r11,%rcx,8), %xmm2	# p[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rcx
	cmpq	%r12, %rcx
	jl	.q_inner_j

.q_store_i:
	movsd	%xmm0, (%rbx,%rax,8)	# q[i] = acc

	incq	%rax
	cmpq	%r13, %rax
	jl	.q_outer_i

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
