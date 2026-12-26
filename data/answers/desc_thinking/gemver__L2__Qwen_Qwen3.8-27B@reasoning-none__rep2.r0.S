	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)

gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$32, %rsp

	# Assign registers
	mov	%rdi, %r12       # r12 = n
	mov	%rsi, %r13       # r13 = A
	mov	%rdx, %r14       # r14 = u1
	mov	%rcx, %r15       # r15 = v1
	mov	%r8, %rbx        # rbx = u2
	mov	%r9, %r8         # r8  = v2
	mov	16(%rbp), %rsi   # rsi = w
	mov	24(%rbp), %rdx   # rdx = x
	mov	32(%rbp), %rcx   # rcx = y
	mov	40(%rbp), %r9    # r9  = z
	# xmm0 = alpha, xmm1 = beta

	# STEP 1: A = A + u1*v1^T + u2*v2^T
	mov	%r12, %r10
	dec	%r10
.Ls1_i:
	test	%r10, %r10
	jl	.Ls1_end
	mov	%r10, %r11
	shl	$3, %r11
	movsd	(%r14,%r11), %xmm2
	movsd	(%rbx,%r11), %xmm3
	mov	%r10, %rax
	imul	%r12, %rax
	shl	$3, %rax
	lea	(%r13,%rax), %rax
	mov	%r12, %r10
	dec	%r10
.Ls1_j:
	test	%r10, %r10
	jl	.Ls1_jend
	mov	%r10, %r11
	shl	$3, %r11
	movsd	(%r15,%r11), %xmm4
	movsd	(%r8,%r11), %xmm5
	mulsd	%xmm2, %xmm4
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	mov	%r10, %r11
	shl	$3, %r11
	addsd	(%rax,%r11), %xmm4
	movsd	%xmm4, (%rax,%r11)
	dec	%r10
	jmp	.Ls1_j
.Ls1_jend:
	dec	%r10
	jmp	.Ls1_i
.Ls1_end:

	# STEP 2: x = x + beta*A^T*y + z
	mov	%r12, %r10
	dec	%r10
.Ls2_i:
	test	%r10, %r10
	jl	.Ls2_end
	pxor	%xmm4, %xmm4
	mov	%r12, %r11
	dec	%r11
.Ls2_j:
	test	%r11, %r11
	jl	.Ls2_jend
	mov	%r11, %rax
	imul	%r12, %rax
	add	%r10, %rax
	shl	$3, %rax
	mov	%r11, %r11
	shl	$3, %r11
	movsd	(%r13,%rax), %xmm5
	mulsd	(%rcx,%r11), %xmm5
	addsd	%xmm5, %xmm4
	dec	%r11
	jmp	.Ls2_j
.Ls2_jend:
	mov	%r10, %r11
	shl	$3, %r11
	mulsd	%xmm1, %xmm4
	movsd	(%r9,%r11), %xmm5
	addsd	%xmm5, %xmm4
	addsd	(%rdx,%r11), %xmm4
	movsd	%xmm4, (%rdx,%r11)
	dec	%r10
	jmp	.Ls2_i
.Ls2_end:

	# STEP 3: w = w + alpha*A*x
	mov	%r12, %r10
	dec	%r10
.Ls3_i:
	test	%r10, %r10
	jl	.Ls3_end
	mov	%r10, %rax
	imul	%r12, %rax
	shl	$3, %rax
	lea	(%r13,%rax), %rax
	pxor	%xmm4, %xmm4
	mov	%r12, %r11
	dec	%r11
.Ls3_j:
	test	%r11, %r11
	jl	.Ls3_jend
	mov	%r11, %r11
	shl	$3, %r11
	mov	%r11, %r12
	movsd	(%rax,%r12), %xmm5
	shl	$3, %r11
	movsd	(%rdx,%r11), %xmm6
	mulsd	%xmm5, %xmm6
	addsd	%xmm6, %xmm4
	dec	%r11
	jmp	.Ls3_j
.Ls3_jend:
	mov	%r10, %r11
	shl	$3, %r11
	mulsd	%xmm0, %xmm4
	addsd	(%rsi,%r11), %xmm4
	movsd	%xmm4, (%rsi,%r11)
	dec	%r10
	jmp	.Ls3_i
.Ls3_end:

	add	$32, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
