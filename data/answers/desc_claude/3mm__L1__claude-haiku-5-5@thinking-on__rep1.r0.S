# mm3: G = (A*B) * (C*D), with E = A*B and F = C*D stored as scratch.
# Scalar SSE2 (movsd/mulsd/addsd), i-k-j loop order with zero-initialised
# output rows. Each element accumulates in increasing k, matching the naive
# order of summation.
#
# Register roles inside MATMUL (p, q, r, X, Y, R):
#   r12 = p (outer counter), r13 = q, r14 = r
#   r15 = X base, rbx = Y base, rbp = R base
#   r8/r9 = current X/R row, r10 = X row stride, r11 = Y/R row stride

	.text
	.globl	mm3
	.type	mm3, @function

	.macro MATMUL
	mov	%r15, %r8		# current X row
	mov	%rbp, %r9		# current R row
	mov	%r13, %r10
	shl	$3, %r10		# X row stride = q*8
	mov	%r14, %r11
	shl	$3, %r11		# Y/R row stride = r*8
1:						# for each row i of R
	mov	%r9, %rdx		# zero R row i
	mov	%r14, %rbp
	xorpd	%xmm0, %xmm0
2:
	movsd	%xmm0, (%rdx)
	add	$8, %rdx
	dec	%rbp
	jnz	2b

	mov	%r13, %rsi		# k counter
	mov	%r8, %rdi		# X[i][0]
	mov	%rbx, %rcx		# Y[0][0]
3:						# for each k
	movsd	(%rdi), %xmm1		# a = X[i][k]
	mov	%rcx, %rax		# Y[k][0]
	mov	%r9, %rdx		# R[i][0]
	mov	%r14, %rbp		# j counter
4:						# for each j
	movsd	(%rax), %xmm2
	mulsd	%xmm1, %xmm2		# a * Y[k][j]
	addsd	(%rdx), %xmm2		# + R[i][j]
	movsd	%xmm2, (%rdx)
	add	$8, %rax
	add	$8, %rdx
	dec	%rbp
	jnz	4b

	add	$8, %rdi
	add	%r11, %rcx
	dec	%rsi
	jnz	3b

	add	%r10, %r8
	add	%r11, %r9
	dec	%r12
	jnz	1b
	.endm

mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$96, %rsp

	# Frame layout:
	#   0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E, 48 A, 56 B,
	#   64 F, 72 C, 80 D, 88 G
	mov	%rdi, 0(%rsp)
	mov	%rsi, 8(%rsp)
	mov	%rdx, 16(%rsp)
	mov	%rcx, 24(%rsp)
	mov	%r8, 32(%rsp)
	mov	%r9, 40(%rsp)
	# Stack arguments: A at rsp+152, B +160, F +168, C +176, D +184, G +192
	mov	152(%rsp), %rax
	mov	%rax, 48(%rsp)
	mov	160(%rsp), %rax
	mov	%rax, 56(%rsp)
	mov	168(%rsp), %rax
	mov	%rax, 64(%rsp)
	mov	176(%rsp), %rax
	mov	%rax, 72(%rsp)
	mov	184(%rsp), %rax
	mov	%rax, 80(%rsp)
	mov	192(%rsp), %rax
	mov	%rax, 88(%rsp)

	# Stage 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
	mov	0(%rsp), %r12		# p = ni
	mov	16(%rsp), %r13		# q = nk
	mov	8(%rsp), %r14		# r = nj
	mov	48(%rsp), %r15		# X = A
	mov	56(%rsp), %rbx		# Y = B
	mov	40(%rsp), %rbp		# R = E
	MATMUL

	# Stage 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
	mov	8(%rsp), %r12		# p = nj
	mov	32(%rsp), %r13		# q = nm
	mov	24(%rsp), %r14		# r = nl
	mov	72(%rsp), %r15		# X = C
	mov	80(%rsp), %rbx		# Y = D
	mov	64(%rsp), %rbp		# R = F
	MATMUL

	# Stage 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
	mov	0(%rsp), %r12		# p = ni
	mov	8(%rsp), %r13		# q = nj
	mov	24(%rsp), %r14		# r = nl
	mov	40(%rsp), %r15		# X = E
	mov	64(%rsp), %rbx		# Y = F
	mov	88(%rsp), %rbp		# R = G
	MATMUL

	add	$96, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
