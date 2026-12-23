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

	# r12 = m (from rdi)
	movq	%rdi, %r12
	# r13 = n (from rsi)
	movq	%rsi, %r13
	# r14 = A (from rdx)
	movq	%rdx, %r14
	# r15 = s (from rcx)
	movq	%rcx, %r15
	# rbx = q (from r8)
	movq	%r8, %rbx
	# r11 = p (from r9)
	movq	%r9, %r11
	# r10 = r (from [rsp+8] at entry, which is now [rbp+8] after push rbp? No...)
	# At entry, 7th arg is at [rsp]. After push rbp, it's at [rbp]. After push rbx, it's at [rbp+8].
	# After push r12, r13, r14, r15, it's at [rbp+32].
	movq	(%rbp+32), %r10

	# r10 = r (pointer to vector r of length n)

	# Compute s = A^T r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], for j = 0..m-1

	# Compute q = A p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], for i = 0..n-1

	# We'll do two separate double loops.

	# ---- Compute s = A^T r ----
	# j from 0 to m-1
	movq	$0, %rax		# j
	cmpq	%r12, %rax
	je	.s_done
	jg	.s_done

.s_outer_j:
	# j is in %rax
	movq	$0, %rcx		# i
	movsd	$0.0, %xmm0		# acc

	# i from 0 to n-1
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
	# i from 0 to n-1
	movq	$0, %rax		# i
	cmpq	%r13, %rax
	je	.q_done
	jg	.q_done

.q_outer_i:
	# i is in %rax
	movq	$0, %rcx		# j
	movsd	$0.0, %xmm0		# acc

	# j from 0 to m-1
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

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
