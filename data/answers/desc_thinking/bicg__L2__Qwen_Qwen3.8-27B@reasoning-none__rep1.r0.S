	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack=r
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	
	mov	rbx, rdi
	mov	r12, rsi
	mov	r13, rdx
	mov	r14, rcx
	mov	r15, r8
	mov	rax, r9
	mov	r10, [rsp+40]
	
	# s = A^T * r
	mov	ecx, 0
.Ls_j:
	cmp	rbx, 1
	jl	.Ls_done
	pxor	xmm0, xmm0
	mov	r8, rcx
	shl	r8, 3
	mov	rdi, r13
	add	rdi, r8
	mov	r9, r10
	mov	r11, rbx
	shl	r11, 3
	mov	r10, r12
.Ls_i:
	test	r10, r10
	jle	.Ls_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	add	rdi, r11
	add	r9, 8
	dec	r10
	jmp	.Ls_i
.Ls_st:
	movsd	[r14 + rcx*8], xmm0
	inc	ecx
	cmp	ecx, ebx
	jl	.Ls_j
.Ls_done:
	
	# q = A * p
	mov	esi, 0
.Lq_i:
	cmp	r12, 1
	jl	.Lq_done
	pxor	xmm0, xmm0
	mov	r8, rsi
	imul	r8, rbx
	shl	r8, 3
	mov	rdi, r13
	add	rdi, r8
	mov	r9, rax
	mov	r10, rbx
.Lq_j:
	test	r10, r10
	jle	.Lq_st
	movsd	xmm1, [rdi]
	movsd	xmm2, [r9]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	add	rdi, 8
	add	r9, 8
	dec	r10
	jmp	.Lq_j
.Lq_st:
	movsd	[r15 + rsi*8], xmm0
	inc	esi
	cmp	esi, r12
	jl	.Lq_i
.Lq_done:
	
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret
	.size	bicg, .-bicg
