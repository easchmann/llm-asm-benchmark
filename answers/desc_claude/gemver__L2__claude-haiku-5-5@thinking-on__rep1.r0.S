	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register use (after prologue):
#   r12 = n, r13 = A, r14 = u1, r15 = v1, rbx = u2 (then y), rbp = v2 (then z)
#   xmm0 = alpha, xmm1 = beta
#
# Stack arguments at entry (after 6 pushes, 48 bytes):
#   w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp)

gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# n
	mov	%rsi, %r13		# A
	mov	%rdx, %r14		# u1
	mov	%rcx, %r15		# v1
	mov	%r8,  %rbx		# u2
	mov	%r9,  %rbp		# v2

	# ---- Phase 1: A += u1*v1^T + u2*v2^T ----
	xor	%eax, %eax		# i = 0
1:	cmp	%r12, %rax
	jge	2f
	movsd	(%r14,%rax,8), %xmm2	# u1[i]
	movsd	(%rbx,%rax,8), %xmm3	# u2[i]
	mov	%rax, %r10
	imul	%r12, %r10
	lea	(%r13,%r10,8), %r11	# row i of A
	xor	%edx, %edx		# j = 0
3:	cmp	%r12, %rdx
	jge	4f
	movsd	(%r15,%rdx,8), %xmm4	# v1[j]
	mulsd	%xmm2, %xmm4		# u1[i]*v1[j]
	movsd	(%rbp,%rdx,8), %xmm5	# v2[j]
	mulsd	%xmm3, %xmm5		# u2[i]*v2[j]
	movsd	(%r11,%rdx,8), %xmm6	# A[i][j]
	addsd	%xmm4, %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%r11,%rdx,8)
	inc	%rdx
	jmp	3b
4:	inc	%rax
	jmp	1b
2:

	# ---- Phase 2: x = x + beta*A^T*y + z ----
	mov	64(%rsp), %rdi		# x
	mov	72(%rsp), %rbx		# y
	mov	80(%rsp), %rbp		# z
	xor	%eax, %eax		# j = 0
5:	cmp	%r12, %rax
	jge	6f
	movsd	(%rbx,%rax,8), %xmm2	# y[j]
	mulsd	%xmm1, %xmm2		# beta*y[j]
	mov	%rax, %r10
	imul	%r12, %r10
	lea	(%r13,%r10,8), %r11	# row j of A
	xor	%edx, %edx		# i = 0
7:	cmp	%r12, %rdx
	jge	8f
	movsd	(%r11,%rdx,8), %xmm3	# A[j][i]
	mulsd	%xmm2, %xmm3
	addsd	(%rdi,%rdx,8), %xmm3	# x[i] += ...
	movsd	%xmm3, (%rdi,%rdx,8)
	inc	%rdx
	jmp	7b
8:	inc	%rax
	jmp	5b
6:	xor	%eax, %eax		# x[i] += z[i]
9:	cmp	%r12, %rax
	jge	10f
	movsd	(%rdi,%rax,8), %xmm3
	addsd	(%rbp,%rax,8), %xmm3
	movsd	%xmm3, (%rdi,%rax,8)
	inc	%rax
	jmp	9b
10:

	# ---- Phase 3: w = w + alpha*A*x ----
	mov	56(%rsp), %r8		# w
	xor	%eax, %eax		# i = 0
11:	cmp	%r12, %rax
	jge	12f
	mov	%rax, %r10
	imul	%r12, %r10
	lea	(%r13,%r10,8), %r11	# row i of A
	xorpd	%xmm2, %xmm2		# acc = 0
	xor	%edx, %edx		# j = 0
13:	cmp	%r12, %rdx
	jge	14f
	movsd	(%r11,%rdx,8), %xmm3	# A[i][j]
	mulsd	(%rdi,%rdx,8), %xmm3	# * x[j]
	addsd	%xmm3, %xmm2
	inc	%rdx
	jmp	13b
14:	mulsd	%xmm0, %xmm2		# alpha*acc
	addsd	(%r8,%rax,8), %xmm2	# w[i] += ...
	movsd	%xmm2, (%r8,%rax,8)
	inc	%rax
	jmp	11b
12:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
