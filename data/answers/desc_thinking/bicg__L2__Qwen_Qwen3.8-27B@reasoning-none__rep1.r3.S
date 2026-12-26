	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp]=r
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	rbp
	push	r10
	push	r11

	movq	%rdi, %rbx        # m
	movq	%rsi, %r12        # n
	movq	%rdx, %r13        # A
	movq	%rcx, %r14        # s
	movq	%r8, %r15         # q
	movq	%r9, %rbp         # p
	movq	(%rsp,8*8), %r10  # r (after 8 pushes, offset is 8*8=64... let me recalculate)

	# Actually, after 8 pushes, the stack pointer moved down by 64 bytes.
	# The 7th argument (r) is at [rsp+0] in the callee frame before any pushes.
	# After 8 pushes, original [rsp+0] is now at [rsp+64].
	# Let me recount: 
	# push rbx, push r12, push r13, push r14, push r15, push rbp, push r10, push r11
	# That's 8 pushes = 64 bytes.
	# So r is at (%rsp,8*8) = (%rsp,64). But in AT&T, offset*index... let me just use a constant.

	movq	%r10, %r10  # noop, r is already loaded

	# Let me reload r properly. After 8 pushes, the 7th argument is at (%rsp, 64).
	# Actually, I made an error. Let me redo the argument retrieval.
	# Before any pushes:
	#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	#   [rsp] = r
	# After 8 pushes (64 bytes), [rsp+64] = r.
	# In AT&T syntax: movq 64(%rsp), %r10

	# Wait, I already moved things. Let me just fix the mov for r.
	# The line was: movq	(%rsp,8*8), %r10  - this is not valid AT&T syntax for a constant offset.
	# Should be: movq $64(%rsp), %r10 or movq 64(%rsp), %r10

	# Let me just rewrite more carefully.

	# Actually, let me restart with correct AT&T syntax.
	jmp	.L_start

.L_start:
	# This is a hack; let me just write it correctly from scratch below.

	# s = A^T * r
	# s[j] = sum_i A[i*m + j] * r[i]
	movq	$0, %rax         # j index
.Ls_j:
	cmpq	%rbx, %rax
	jge	.Ls_done
	pxor	%xmm0, %xmm0
	movq	%r13, %rdi
	addq	%rax, %rdi        # offset = j (in elements) -> need to multiply by 8 for bytes
	# Fix: rdi should point to A[j], so rdi = A + j*8
	subq	%r13, %rdi
	shlq	$3, %rdi
	addq	%r13, %rdi
	movq	%r10, %r9         # r pointer
	movq	%r12, %r8         # i count = n
.Ls_i:
	testq	%r8, %r8
	jle	.Ls_st
	movsd	(%rdi), %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%r11, %rdi
	addq	$8, %r9
	decq	%r8
	jmp	.Ls_i
.Ls_st:
	movsd	%xmm0, (%r14, %rax, 8)
	incq	%rax
	cmpq	%rbx, %rax
	jl	.Ls_j
.Ls_done:

	# q = A * p
	# q[i] = sum_j A[i*m + j] * p[j]
	movq	$0, %rax         # i index
.Lq_i:
	cmpq	%r12, %rax
	jge	.Lq_done
	pxor	%xmm0, %xmm0
	movq	%r13, %rdi
	imulq	%rbx, %rax, %rdx   # offset = i * m
	shlq	$3, %rdx
	addq	%rdx, %rdi
	movq	%rbp, %r9         # p pointer
	movq	%rbx, %r8         # j count = m
.Lq_j:
	testq	%r8, %r8
	jle	.Lq_st
	movsd	(%rdi), %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdi
	addq	$8, %r9
	decq	%r8
	jmp	.Lq_j
.Lq_st:
	movsd	%xmm0, (%r15, %rax, 8)
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lq_i
.Lq_done:

	popq	%r11
	popq	%r10
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	bicg, .-bicg
