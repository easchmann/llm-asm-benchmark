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

	movq	rbx, rdi        # m
	movq	r12, rsi        # n
	movq	r13, rdx        # A
	movq	r14, rcx        # s
	movq	r15, r8         # q
	movq	rbp, r9         # p
	movq	r10, [rsp+48]   # r

	# s = A^T * r
	# s[j] = sum_i A[i*m + j] * r[i]
	movq	rax, $0         # j index
.Ls_j:
	cmpq	rax, rbx
	jge	.Ls_done
	pxor	xmm0, xmm0
	movq	rdi, r13
	addq	rdi, rax        # offset = j (in elements)
	movq	r9, r10         # r pointer
	movq	r11, rbx
	shlq	$3, r11         # stride = m * 8 bytes
	movq	r8, r12         # i count = n
.Ls_i:
	testq	r8, r8
	jle	.Ls_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	addq	rdi, r11
	addq	r9, $8
	decq	r8
	jmp	.Ls_i
.Ls_st:
	movsd	[r14 + rax*8], xmm0
	incq	rax
	cmpq	rax, rbx
	jl	.Ls_j
.Ls_done:

	# q = A * p
	# q[i] = sum_j A[i*m + j] * p[j]
	movq	rax, $0         # i index
.Lq_i:
	cmpq	rax, r12
	jge	.Lq_done
	pxor	xmm0, xmm0
	movq	rdi, r13
	imulq	rdx, rbx, rax   # offset = i * m
	shlq	$3, rdx
	addq	rdi, rdx
	movq	r9, rbp         # p pointer
	movq	r8, rbx         # j count = m
.Lq_j:
	testq	r8, r8
	jle	.Lq_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	addq	rdi, $8
	addq	r9, $8
	decq	r8
	jmp	.Lq_j
.Lq_st:
	movsd	[r15 + rax*8], xmm0
	incq	rax
	cmpq	rax, r12
	jl	.Lq_i
.Lq_done:

	popq	r11
	popq	r10
	popq	rbp
	popq	r15
	popq	r14
	popq	r13
	popq	r12
	popq	rbx
	ret
	.size	bicg, .-bicg
