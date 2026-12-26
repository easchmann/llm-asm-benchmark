	.text
	.globl	mm2
	.type	mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register use on entry (System V):
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A
#   xmm0=alpha xmm1=beta
#   stack (before pushes): B at 8(%rsp), C at 16(%rsp), D at 24(%rsp)
#
# Plain scalar SSE2 implementation.
mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# After 6 pushes the stack arguments are at:
	#   B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
	mov	%rdi, %r12		# r12 = ni
	mov	%rsi, %r13		# r13 = nj
	mov	%rdx, %r14		# r14 = nk
	mov	%rcx, %r15		# r15 = nl
	mov	%r8, %rbx		# rbx = tmp write pointer
	mov	%r9, %rbp		# rbp = A row pointer (row i)
	mov	56(%rsp), %r10		# r10 = B base
	mov	64(%rsp), %r11		# r11 = C base

	# ---------------- Phase 1: tmp = alpha * (A * B) ----------------
	lea	(,%r13,8), %rdx		# rdx = nj*8 (stride between B rows)
	xor	%r8, %r8		# i = 0
.Li1:
	cmp	%r12, %r8
	jge	.Ldone1
	xor	%r9, %r9		# j = 0
	mov	%r10, %rdi		# rdi = B column start (B[0][0])
.Lj1:
	cmp	%r13, %r9
	jge	.Lj1end
	xorpd	%xmm2, %xmm2		# acc = 0
	mov	%rbp, %rsi		# rsi = &A[i][0]
	mov	%rdi, %rax		# rax = &B[0][j]
	mov	%r14, %rcx		# k counter = nk
.Lk1:
	movsd	(%rsi), %xmm3		# A[i][k]
	mulsd	(%rax), %xmm3		# * B[k][j]
	addsd	%xmm3, %xmm2
	add	$8, %rsi
	add	%rdx, %rax		# next B row
	dec	%rcx
	jnz	.Lk1
	mulsd	%xmm0, %xmm2		# alpha * sum
	movsd	%xmm2, (%rbx)		# tmp[i][j]
	add	$8, %rbx
	add	$8, %rdi		# next column of B
	inc	%r9
	jmp	.Lj1
.Lj1end:
	lea	(%rbp,%r14,8), %rbp	# A row += nk*8
	inc	%r8
	jmp	.Li1
.Ldone1:

	# ---------------- Phase 2: D = beta*D + tmp * C ----------------
	# rbx now = tmp + ni*nj*8; recover tmp base.
	mov	%r12, %rax
	imul	%r13, %rax
	shl	$3, %rax
	mov	%rbx, %rbp
	sub	%rax, %rbp		# rbp = tmp base (row pointer)

	mov	72(%rsp), %rsi		# rsi = D write pointer
	lea	(,%r15,8), %rdx		# rdx = nl*8 (stride between C rows)
	xor	%r8, %r8		# i = 0
.Li2:
	cmp	%r12, %r8
	jge	.Ldone2
	xor	%r9, %r9		# j = 0
	mov	%r11, %rdi		# rdi = C column start (C[0][0])
.Lj2:
	cmp	%r15, %r9
	jge	.Lj2end
	xorpd	%xmm2, %xmm2		# acc = 0
	mov	%rbp, %rax		# rax = &tmp[i][0]
	mov	%rdi, %r10		# r10 = &C[0][j]
	mov	%r13, %rcx		# k counter = nj
.Lk2:
	movsd	(%rax), %xmm3		# tmp[i][k]
	mulsd	(%r10), %xmm3		# * C[k][j]
	addsd	%xmm3, %xmm2
	add	$8, %rax
	add	%rdx, %r10		# next C row
	dec	%rcx
	jnz	.Lk2
	movsd	(%rsi), %xmm3		# D[i][j]
	mulsd	%xmm1, %xmm3		# beta * D[i][j]
	addsd	%xmm2, %xmm3		# + sum
	movsd	%xmm3, (%rsi)
	add	$8, %rsi
	add	$8, %rdi		# next column of C
	inc	%r9
	jmp	.Lj2
.Lj2end:
	lea	(%rbp,%r13,8), %rbp	# tmp row += nj*8
	inc	%r8
	jmp	.Li2
.Ldone2:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
