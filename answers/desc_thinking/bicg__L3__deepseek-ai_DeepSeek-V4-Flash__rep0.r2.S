	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	/* System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp		# align stack to 16 after 6 pushes + 8 = 56 bytes

	# Save arguments
	movq	%rdi, %rbp		# m
	movq	%rsi, %rbx		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# s
	movq	%r8,  %r14		# q
	movq	%r9,  %r15		# p
	# r is at 48 (6*8) + 8 (subq) = 56 bytes from original rsp
	# But after pushes, rsp points to the 6th saved reg. Original stack + 48+8 = r
	movq	48(%rsp), %rsi		# since we've pushed 6 regs (48 bytes) and did subq 8, so r is at offset 48+8=56 from rsp? 
	# Actually: after 6 pushes, rsp = original - 48. subq 8 => rsp = original - 56.
	# The 7th argument is at original+8 (since return addr took 8). So offset from rsp = (original+8) - (original-56) = 64.
	# So use 64(%rsp). Let's fix.
	movq	64(%rsp), %rsi		# r

	# Compute s = A^T * r
	# s[i] = sum_{j=0}^{n-1} A[j*m + i] * r[j]
	xorq	%rcx, %rcx		# i = 0
.Ls_loop:
	cmpq	%rbp, %rcx
	jge	.Ls_done

	xorpd	%xmm0, %xmm0		# sum = 0
	xorq	%rdx, %rdx		# j = 0
.Ls_inner:
	cmpq	%rbx, %rdx
	jge	.Ls_inner_end

	# address = A + (j*m + i)*8
	movq	%rdx, %rax
	imulq	%rbp, %rax
	addq	%rcx, %rax
	movsd	(%r12,%rax,8), %xmm1
	mulsd	(%rsi,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rdx
	jmp	.Ls_inner
.Ls_inner_end:
	movsd	%xmm0, (%r13,%rcx,8)
	incq	%rcx
	jmp	.Ls_loop
.Ls_done:

	# Compute q = A * p
	# q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i]
	xorq	%rcx, %rcx		# j = 0
.Lq_loop:
	cmpq	%rbx, %rcx
	jge	.Lq_done

	xorpd	%xmm0, %xmm0		# sum = 0
	xorq	%rdx, %rdx		# i = 0
.Lq_inner:
	cmpq	%rbp, %rdx
	jge	.Lq_inner_end

	# address = A + (j*m + i)*8
	movq	%rcx, %rax
	imulq	%rbp, %rax
	addq	%rdx, %rax
	movsd	(%r12,%rax,8), %xmm1
	mulsd	(%r15,%rdx,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rdx
	jmp	.Lq_inner
.Lq_inner_end:
	movsd	%xmm0, (%r14,%rcx,8)
	incq	%rcx
	jmp	.Lq_loop
.Lq_done:

	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
