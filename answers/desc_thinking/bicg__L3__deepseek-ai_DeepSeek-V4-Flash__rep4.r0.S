	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack offset 8 = r
bicg:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %r12		# m
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# A
	mov	%rcx, %r15		# s
	mov	%r8, %rbx		# q
	mov	%r9, %rcx		# p
	mov	16(%rbp), %rdx		# r

	# ---------- Compute s = A^T * r ----------
	# For each j in 0..m-1: s[j] = sum_i A[i*m + j] * r[i]
	xor	%rax, %rax		# j = 0
.Ls_loop:
	# Initialize sum to zero
	xorpd	%xmm0, %xmm0
	# For each i in 0..n-1
	xor	%r9, %r9		# i = 0
	# A pointer offset for column j: r14 + i*m + j
	# We'll step with stride m
	mov	%r14, %r8		# temp A pointer for this column
	add	%rax, %r8		# + j
.Ls_inner:
	movsd	(%r8), %xmm1		# A[i*m + j]
	movsd	(%rdx,%r9,8), %xmm2	# r[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	# next i: A pointer += m, r index +=1
	add	%r12, %r8
	inc	%r9
	cmp	%r13, %r9
	jl	.Ls_inner

	# store result
	movsd	%xmm0, (%r15,%rax,8)
	inc	%rax
	cmp	%r12, %rax
	jl	.Ls_loop

	# ---------- Compute q = A * p ----------
	# For each i in 0..n-1: q[i] = sum_j A[i*m + j] * p[j]
	xor	%rax, %rax		# i = 0
.Lq_loop:
	xorpd	%xmm0, %xmm0
	# p pointer base
	mov	%rcx, %r8		# p
	# A row start: r14 + i*m
	mov	%r14, %r9
	imul	%r12, %rax, %r10	# i*m (with i = rax)
	add	%r10, %r9
	# j loop
	xor	%r11, %r11		# j=0
.Lq_inner:
	movsd	(%r9,%r11,8), %xmm1	# A[i*m + j]
	movsd	(%r8,%r11,8), %xmm2	# p[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%r11
	cmp	%r12, %r11
	jl	.Lq_inner
	movsd	%xmm0, (%rbx,%rax,8)
	inc	%rax
	cmp	%r13, %rax
	jl	.Lq_loop

	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	bicg, .-bicg
