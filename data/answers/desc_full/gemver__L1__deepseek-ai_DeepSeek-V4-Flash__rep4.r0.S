	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = u1
	# rcx = v1
	# r8  = u2
	# r9  = v2
	# 8(%rsp)  = w
	# 16(%rsp) = x
	# 24(%rsp) = y
	# 32(%rsp) = z
	
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	subq	$8, %rsp
	
	mov	%rdi, %r10		# n
	mov	%rsi, %r11		# A
	mov	%rdx, %r12		# u1
	mov	%rcx, %r13		# v1
	mov	%r8,  %r14		# u2
	mov	%r9,  %r15		# v2
	
	mov	16(%rsp), %rbx		# w
	mov	24(%rsp), %rax		# x
	mov	32(%rsp), %rcx		# y
	mov	40(%rsp), %rdx		# z
	
	# --- Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---
	xor	%r8, %r8		# i = 0
.L1_loop_i:
	xor	%r9, %r9		# j = 0
	movsd	(%r12,%r8,8), %xmm2	# u1[i]
	movsd	(%r14,%r8,8), %xmm3	# u2[i]
	
.L1_loop_j:
	# a_ij += u1[i]*v1[j] + u2[i]*v2[j]
	movsd	(%r13,%r9,8), %xmm4	# v1[j]
	movsd	(%r15,%r9,8), %xmm5	# v2[j]
	mulsd	%xmm2, %xmm4
	mulsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm5
	
	# load old A[i][j]
	mov	%r11, %rax
	imul	%r8, %rax
	add	%r9, %rax
	shl	$3, %rax
	add	%rax, %rsi		# &A[i][j]
	
	movsd	(%rsi), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%rsi)
	
	inc	%r9
	cmp	%r10, %r9
	jl	.L1_loop_j
	
	inc	%r8
	cmp	%r10, %r8
	jl	.L1_loop_i

	# --- Part 2: x[i] += beta * sum_j A[j][i] * y[j] + z[i] ---
	xor	%r8, %r8		# i = 0
.L2_loop_i:
	xorpd	%xmm7, %xmm7		# sum = 0.0
	xor	%r9, %r9		# j = 0
.L2_loop_j:
	# sum += A[j][i] * y[j]
	# A[j][i] at address A + j*n*8 + i*8
	mov	%r11, %rax
	imul	%r9, %rax
	add	%r8, %rax
	shl	$3, %rax
	mov	(%rsi,%rax), %xmm4	# load A[j][i]
	mulsd	(%rcx,%r9,8), %xmm4	# * y[j]
	addsd	%xmm4, %xmm7
	inc	%r9
	cmp	%r10, %r9
	jl	.L2_loop_j
	
	# x[i] += beta * sum + z[i]
	movsd	(%r8*8,%rax), %xmm4	# WARNING: rax clobbered — need proper load
	# Better: reload x pointer just for this part
	mov	16(%rsp), %r12		# w (reuse r12 but we need original u1? We already used it; now repurpose)
	# Actually we stored x in rax earlier, but after loop, let's reload:
	mov	16(%rsp), %rbx		# w (original)
	mov	24(%rsp), %r12		# x
	mov	32(%rsp), %r13		# y (need for later? yes)
	mov	40(%rsp), %r14		# z
	
	movsd	(%r12,%r8,8), %xmm5	# x[i]
	mulsd	%xmm1, %xmm7		# beta * sum
	addsd	%xmm7, %xmm5
	addsd	(%r14,%r8,8), %xmm5
	movsd	%xmm5, (%r12,%r8,8)
	
	inc	%r8
	cmp	%r10, %r8
	jl	.L2_loop_i

	# --- Part 3: w[i] += alpha * sum_j A[i][j] * x[j] ---
	xor	%r8, %r8		# i = 0
.L3_loop_i:
	xorpd	%xmm7, %xmm7		# sum = 0.0
	xor	%r9, %r9		# j = 0
.L3_loop_j:
	# sum += A[i][j] * x[j]
	mov	%r11, %rax
	imul	%r8, %rax
	add	%r9, %rax
	shl	$3, %rax
	mov	(%rsi,%rax), %xmm4	# A[i][j]
	mulsd	(%r12,%r9,8), %xmm4	# * x[j]
	addsd	%xmm4, %xmm7
	inc	%r9
	cmp	%r10, %r9
	jl	.L3_loop_j
	
	# w[i] += alpha * sum
	movsd	(%rbx,%r8,8), %xmm5	# w[i]
	mulsd	%xmm0, %xmm7		# alpha * sum
	addsd	%xmm7, %xmm5
	movsd	%xmm5, (%rbx,%r8,8)
	
	inc	%r8
	cmp	%r10, %r8
	jl	.L3_loop_i
	
	addq	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	gemver, .-gemver
