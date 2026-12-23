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

	mov	rbx, rdi        # m
	mov	r12, rsi        # n
	mov	r13, rdx        # A
	mov	r14, rcx        # s
	mov	r15, r8         # q
	mov	rbp, r9         # p
	mov	r10, [rsp+48]   # r

	# s = A^T * r
	# s[j] = sum_i A[i*m + j] * r[i]
	mov	rax, 0x0        # j index
.Ls_j:
	cmp	rax, rbx
	jge	.Ls_done
	pxor	xmm0, xmm0
	mov	rdi, r13
	add	rdi, rax        # offset = j (in elements)
	mov	r9, r10         # r pointer
	mov	r11, rbx
	shl	r11, 3          # stride = m * 8 bytes
	mov	r8, r12         # i count = n
.Ls_i:
	test	r8, r8
	jle	.Ls_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	add	rdi, r11
	add	r9, 8
	dec	r8
	jmp	.Ls_i
.Ls_st:
	movsd	[r14 + rax*8], xmm0
	inc	rax
	cmp	rax, rbx
	jl	.Ls_j
.Ls_done:

	# q = A * p
	# q[i] = sum_j A[i*m + j] * p[j]
	mov	rax, 0x0        # i index
.Lq_i:
	cmp	rax, r12
	jge	.Lq_done
	pxor	xmm0, xmm0
	mov	rdi, r13
	imul	rdx, rbx, rax   # offset = i * m
	shl	rdx, 3
	add	rdi, rdx
	mov	r9, rbp         # p pointer
	mov	r8, rbx         # j count = m
.Lq_j:
	test	r8, r8
	jle	.Lq_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	add	rdi, 8
	add	r9, 8
	dec	r8
	jmp	.Lq_j
.Lq_st:
	movsd	[r15 + rax*8], xmm0
	inc	rax
	cmp	rax, r12
	jl	.Lq_i
.Lq_done:

	pop	r11
	pop	r10
	pop	rbp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret
	.size	bicg, .-bicg
