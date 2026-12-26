	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Parameters (System V ABI):
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double *)
	# %rcx = s (double *)
	# %r8  = q (double *)
	# %r9  = p (const double *)
	# 7th arg r is on stack at 8(%rsp)

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r10		# m
	mov	%rsi, %r11		# n
	mov	%rdx, %rbx		# A
	mov	%rcx, %r12		# s
	mov	%r8,  %r13		# q
	mov	%r9,  %r14		# p
	mov	8(%rbp), %r15		# r (7th arg)

	# Part 1: s = A^T * r
	# s[j] = sum over i of A[i*m + j] * r[i]
	# A is row-major: element (i,j) is at A[i*m + j]
	test	%r10, %r10
	jle	.Lpart2
	test	%r11, %r11
	jle	.Lpart2

	mov	$0, %r9			# j = 0
.Lp1_outer:
	movapd	%xmm0, %xmm0		# xmm0 = 0.0

	mov	$0, %r8			# i = 0
.Lp1_inner:
	mov	%r8, %rax		# rax = i
	imul	%r10, %rax		# rax = i*m
	add	%r9, %rax		# rax = i*m + j
	lea	(%rbx,%rax,8), %rax	# rax = &A[i*m+j]
	movsd	(%rax), %xmm1		# xmm1 = A[i*m+j]
	movsd	(%r15,%r8,8), %xmm2	# xmm2 = r[i]
	mulpd	%xmm2, %xmm1		# xmm1 = [A*r, A*r]
	unpcklpd	%xmm1, %xmm1		# xmm1 = [A*r, A*r]
	addpd	%xmm1, %xmm0		# xmm0 += [A*r, A*r]
	inc	%r8
	cmp	%r11, %r8
	jl	.Lp1_inner

	# Extract the first double from xmm0 and store to s[j]
	shufpd	$0x0, %xmm0, %xmm0	# xmm0 = [elem0, elem0]
	movsd	%xmm0, (%r12,%r9,8)	# s[j] = acc

	inc	%r9
	cmp	%r10, %r9
	jl	.Lp1_outer

.Lpart2:
	# Part 2: q = A * p
	# q[i] = sum over j of A[i*m + j] * p[j]
	test	%r11, %r11
	jle	.Lepilogue
	test	%r10, %r10
	jle	.Lepilogue

	mov	$0, %r8			# i = 0
.Lp2_outer:
	movapd	%xmm0, %xmm0		# xmm0 = 0.0

	mov	$0, %r9			# j = 0
.Lp2_inner:
	mov	%r8, %rax		# rax = i
	imul	%r10, %rax		# rax = i*m
	add	%r9, %rax		# rax = i*m + j
	lea	(%rbx,%rax,8), %rax	# rax = &A[i*m+j]
	movsd	(%rax), %xmm1		# xmm1 = A[i*m+j]
	movsd	(%r14,%r9,8), %xmm2	# xmm2 = p[j]
	mulpd	%xmm2, %xmm1		# xmm1 = [A*p, A*p]
	unpcklpd	%xmm1, %xmm1		# xmm1 = [A*p, A*p]
	addpd	%xmm1, %xmm0		# xmm0 += [A*p, A*p]
	inc	%r9
	cmp	%r10, %r9
	jl	.Lp2_inner

	# Extract the first double from xmm0 and store to q[i]
	shufpd	$0x0, %xmm0, %xmm0	# xmm0 = [elem0, elem0]
	movsd	%xmm0, (%r13,%r8,8)	# q[i] = acc

	inc	%r8
	cmp	%r11, %r8
	jl	.Lp2_outer

.Lepilogue:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	bicg, .-bicg
