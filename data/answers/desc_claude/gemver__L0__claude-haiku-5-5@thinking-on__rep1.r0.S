	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack (after 6 pushes): 56(%rsp) = w, 64(%rsp) = x, 72(%rsp) = y, 80(%rsp) = z
#
# Callee-saved registers used: rbx, rbp, r12-r15 (saved/restored).
# No calls are made.

gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = A
	mov	%rdx, %r14		# r14 = u1
	mov	%rcx, %r15		# r15 = v1
	mov	%r8,  %rbx		# rbx = u2
	mov	%r9,  %rbp		# rbp = v2

	# ---- Phase 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j] ----
	xor	%eax, %eax		# i = 0
.Lp1_i:
	cmp	%r12, %rax
	jge	.Lp1_end
	movsd	(%r14,%rax,8), %xmm2	# u1[i]
	movsd	(%rbx,%rax,8), %xmm3	# u2[i]
	mov	%rax, %r11
	imul	%r12, %r11
	lea	(%r13,%r11,8), %r11	# r11 = &A[i*n]
	xor	%r10d, %r10d		# j = 0
.Lp1_j:
	cmp	%r12, %r10
	jge	.Lp1_jend
	movsd	(%r15,%r10,8), %xmm4	# v1[j]
	mulsd	%xmm2, %xmm4		# u1[i]*v1[j]
	movsd	(%r11,%r10,8), %xmm5	# A[i*n+j]
	addsd	%xmm4, %xmm5
	movsd	(%rbp,%r10,8), %xmm6	# v2[j]
	mulsd	%xmm3, %xmm6		# u2[i]*v2[j]
	addsd	%xmm6, %xmm5
	movsd	%xmm5, (%r11,%r10,8)
	add	$1, %r10
	jmp	.Lp1_j
.Lp1_jend:
	add	$1, %rax
	jmp	.Lp1_i
.Lp1_end:

	# ---- Phase 2: x[i] = x[i] + beta*A[j*n+i]*y[j] ----
	mov	64(%rsp), %rdx		# rdx = x
	mov	72(%rsp), %rsi		# rsi = y
	xor	%eax, %eax		# i = 0
.Lp2_i:
	cmp	%r12, %rax
	jge	.Lp2_end
	movsd	(%rdx,%rax,8), %xmm2	# x[i] accumulator
	xor	%r10d, %r10d		# j = 0
.Lp2_j:
	cmp	%r12, %r10
	jge	.Lp2_jend
	mov	%r10, %r11
	imul	%r12, %r11
	add	%rax, %r11		# r11 = j*n + i
	movsd	(%r13,%r11,8), %xmm3	# A[j*n+i]
	mulsd	%xmm1, %xmm3		# beta * A[j*n+i]
	movsd	(%rsi,%r10,8), %xmm4	# y[j]
	mulsd	%xmm4, %xmm3		# * y[j]
	addsd	%xmm3, %xmm2
	add	$1, %r10
	jmp	.Lp2_j
.Lp2_jend:
	movsd	%xmm2, (%rdx,%rax,8)
	add	$1, %rax
	jmp	.Lp2_i
.Lp2_end:

	# ---- Phase 3: x[i] = x[i] + z[i] ----
	mov	64(%rsp), %rdx		# rdx = x
	mov	80(%rsp), %rcx		# rcx = z
	xor	%eax, %eax
.Lp3:
	cmp	%r12, %rax
	jge	.Lp3_end
	movsd	(%rdx,%rax,8), %xmm2
	addsd	(%rcx,%rax,8), %xmm2
	movsd	%xmm2, (%rdx,%rax,8)
	add	$1, %rax
	jmp	.Lp3
.Lp3_end:

	# ---- Phase 4: w[i] = w[i] + alpha*A[i*n+j]*x[j] ----
	mov	56(%rsp), %rdi		# rdi = w
	mov	64(%rsp), %rdx		# rdx = x
	xor	%eax, %eax		# i = 0
.Lp4_i:
	cmp	%r12, %rax
	jge	.Lp4_end
	movsd	(%rdi,%rax,8), %xmm2	# w[i] accumulator
	mov	%rax, %r11
	imul	%r12, %r11
	lea	(%r13,%r11,8), %r11	# r11 = &A[i*n]
	xor	%r10d, %r10d		# j = 0
.Lp4_j:
	cmp	%r12, %r10
	jge	.Lp4_jend
	movsd	(%r11,%r10,8), %xmm3	# A[i*n+j]
	mulsd	%xmm0, %xmm3		# alpha * A[i*n+j]
	movsd	(%rdx,%r10,8), %xmm4	# x[j]
	mulsd	%xmm4, %xmm3		# * x[j]
	addsd	%xmm3, %xmm2
	add	$1, %r10
	jmp	.Lp4_j
.Lp4_jend:
	movsd	%xmm2, (%rdi,%rax,8)
	add	$1, %rax
	jmp	.Lp4_i
.Lp4_end:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
