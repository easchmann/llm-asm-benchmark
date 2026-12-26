	.globl	gesummv
	.text
	.type	gesummv, @function

gesummv:
	# Arguments (System V AMD64):
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp
	sub	$16, %rsp

	movsd	%xmm0, 0(%rsp)		# save alpha
	movsd	%xmm1, 8(%rsp)		# save beta

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = A
	mov	%rdx, %r14		# r14 = B
	mov	%rcx, %r15		# r15 = tmp
	mov	%r8, %rbx		# rbx = x
	mov	%r9, %rbp		# rbp = y

	# ============ Phase 1: tmp[i] = dot(A[i], x) ============
	xor	%r11, %r11		# r11 = i

.Lp1_loop:
	cmp	%r12, %r11
	je	.Lphase2_start

	# rcx = &A[i][0]
	mov	%r11, %rax
	imul	%r12, %rax
	lea	(%r13, %rax, 8), %rcx

	# dot product of row i of A with x
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10, %r10		# r10 = j

.Lp1_inner:
	cmp	%r12, %r10
	je	.Lp1_reduce
	mov	%r12, %rax
	sub	%r10, %rax
	cmp	$4, %rax
	jb	.Lp1_tail

	vmovupd	(%rbx, %r10, 8), %ymm1
	vmulpd	(%rcx, %r10, 8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r10
	jmp	.Lp1_inner

.Lp1_tail:
	cmp	%r12, %r10
	je	.Lp1_reduce
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10
	cmp	%r12, %r10
	je	.Lp1_reduce
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10
	cmp	%r12, %r10
	je	.Lp1_reduce
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10

.Lp1_reduce:
	# Reduce ymm0 (4 doubles) to scalar sum in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0

	movsd	%xmm0, (%r15, %r11, 8)	# tmp[i] = result
	inc	%r11
	jmp	.Lp1_loop

	# ============ Phase 2: y[i] = alpha*tmp[i] + beta*dot(B[i], x) ============
.Lphase2_start:
	xor	%r11, %r11		# r11 = i

.Lp2_loop:
	cmp	%r12, %r11
	je	.Ldone

	# rcx = &B[i][0]
	mov	%r11, %rax
	imul	%r12, %rax
	lea	(%r14, %rax, 8), %rcx

	# dot product of row i of B with x
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10, %r10

.Lp2_inner:
	cmp	%r12, %r10
	je	.Lp2_combine
	mov	%r12, %rax
	sub	%r10, %rax
	cmp	$4, %rax
	jb	.Lp2_tail

	vmovupd	(%rbx, %r10, 8), %ymm1
	vmulpd	(%rcx, %r10, 8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r10
	jmp	.Lp2_inner

.Lp2_tail:
	cmp	%r12, %r10
	je	.Lp2_combine
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10
	cmp	%r12, %r10
	je	.Lp2_combine
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10
	cmp	%r12, %r10
	je	.Lp2_combine
	movsd	(%rbx, %r10, 8), %xmm1
	mulsd	(%rcx, %r10, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%r10

.Lp2_combine:
	# Reduce ymm0 to scalar: bx_i = dot(B[i], x)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0		# xmm0 = bx_i

	# y[i] = alpha * tmp[i] + beta * bx_i
	movsd	(%r15, %r11, 8), %xmm2	# tmp[i]
	movsd	0(%rsp), %xmm3		# alpha
	vmulsd	%xmm3, %xmm2, %xmm2	# alpha * tmp[i]
	movsd	8(%rsp), %xmm3		# beta
	vmulsd	%xmm3, %xmm0, %xmm0	# beta * bx_i
	vaddsd	%xmm2, %xmm0, %xmm0	# sum
	movsd	%xmm0, (%rbp, %r11, 8)	# y[i]

	inc	%r11
	jmp	.Lp2_loop

.Ldone:
	add	$16, %rsp
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	gesummv, .-gesummv
