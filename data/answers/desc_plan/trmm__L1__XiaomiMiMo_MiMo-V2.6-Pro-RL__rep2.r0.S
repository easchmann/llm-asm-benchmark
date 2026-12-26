	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# ---------------------------------------------------------------
	# Arguments (System V AMD64):
	#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	# ---------------------------------------------------------------
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	leaq	(,%rdi,8), %r14		# r14 = 8*m   (row stride of A in bytes)
	leaq	(,%rsi,8), %r15		# r15 = 8*n   (row stride of B in bytes)

	# broadcast alpha into both 64-bit lanes of xmm7
	movsd	%xmm0, %xmm7
	unpcklpd %xmm7, %xmm7

	leaq	(%rdx,%r14), %r9	# r9 = &A[1][0]  (Acol for row i = 0)
	movq	%r14, %rdx
	imulq	%r13, %rdx		# rdx = 8*m*n
	addq	%rcx, %rdx		# rdx = Bend = B + 8*m*n
	movq	%rcx, %rax		# rax = Bi = &B[0][0]
	movq	%r12, %rdi
	decq	%rdi			# rdi = m-1-i  (K iteration count)

	# ============================ row loop =========================
	# invariant: rax = &B[i][0], rdi = m-1-i, r9 = &A[i+1][i]
.Lrow_loop:
	movq	%r13, %rsi		# columns remaining in this row
	movq	%rax, %r11		# pBij = &B[i][0]

	# ------------------ phase A: blocks of 8 columns ---------------
	cmpq	$8, %rsi
	jb	.Lcol2
.Lcol8:
	movupd	(%r11), %xmm1		# acc0 = B[i][j..j+1]
	movupd	16(%r11), %xmm2		# acc1
	movupd	32(%r11), %xmm3		# acc2
	movupd	48(%r11), %xmm4		# acc3

	testq	%rdi, %rdi		# skip K loop when i == m-1
	jz	.Lacc8
	movq	%rdi, %rcx		# rcx = k counter (copy, rdi kept)
	leaq	(%r11,%r15), %r8	# r8  = &B[i+1][j]
	movq	%r9, %r10		# r10 = &A[i+1][i]
.Lk8:
	movsd	(%r10), %xmm5		# a = A[k][i]
	unpcklpd %xmm5, %xmm5		# broadcast to both lanes
	movupd	(%r8), %xmm6
	mulpd	%xmm5, %xmm6
	addpd	%xmm6, %xmm1
	movupd	16(%r8), %xmm6
	mulpd	%xmm5, %xmm6
	addpd	%xmm6, %xmm2
	movupd	32(%r8), %xmm6
	mulpd	%xmm5, %xmm6
	addpd	%xmm6, %xmm3
	movupd	48(%r8), %xmm6
	mulpd	%xmm5, %xmm6
	addpd	%xmm6, %xmm4
	addq	%r14, %r10		# next A[k][i]
	addq	%r15, %r8		# next B row
	decq	%rcx
	jnz	.Lk8
.Lacc8:
	mulpd	%xmm7, %xmm1		# scale by alpha
	mulpd	%xmm7, %xmm2
	mulpd	%xmm7, %xmm3
	mulpd	%xmm7, %xmm4
	movupd	%xmm1, (%r11)
	movupd	%xmm2, 16(%r11)
	movupd	%xmm3, 32(%r11)
	movupd	%xmm4, 48(%r11)
	addq	$64, %r11
	subq	$8, %rsi
	cmpq	$8, %rsi
	jae	.Lcol8

	# ------------------ phase B: blocks of 2 columns ---------------
.Lcol2:
	cmpq	$2, %rsi
	jb	.Lcol1
	movupd	(%r11), %xmm1		# acc = B[i][j..j+1]

	testq	%rdi, %rdi
	jz	.Lacc2
	movq	%rdi, %rcx
	leaq	(%r11,%r15), %r8
	movq	%r9, %r10
.Lk2:
	movsd	(%r10), %xmm5
	unpcklpd %xmm5, %xmm5
	movupd	(%r8), %xmm6
	mulpd	%xmm5, %xmm6
	addpd	%xmm6, %xmm1
	addq	%r14, %r10
	addq	%r15, %r8
	decq	%rcx
	jnz	.Lk2
.Lacc2:
	mulpd	%xmm7, %xmm1
	movupd	%xmm1, (%r11)
	addq	$16, %r11
	subq	$2, %rsi
	jmp	.Lcol2

	# ------------------ phase C: one trailing column ---------------
.Lcol1:
	testq	%rsi, %rsi
	jz	.Lrow_next
	movsd	(%r11), %xmm1		# acc = B[i][j]

	testq	%rdi, %rdi
	jz	.Lacc1
	movq	%rdi, %rcx
	leaq	(%r11,%r15), %r8
	movq	%r9, %r10
.Lk1:
	movsd	(%r10), %xmm5		# a = A[k][i]
	mulsd	(%r8), %xmm5		# a * B[k][j]
	addsd	%xmm5, %xmm1
	addq	%r14, %r10
	addq	%r15, %r8
	decq	%rcx
	jnz	.Lk1
.Lacc1:
	mulsd	%xmm7, %xmm1
	movsd	%xmm1, (%r11)

	# ------------------ next row -----------------------------------
.Lrow_next:
	addq	%r15, %rax		# Bi += 8*n
	leaq	8(%r9,%r14), %r9	# Acol += 8*m + 8  -> &A[i+2][i+1]
	decq	%rdi			# k count for next row
	cmpq	%rdx, %rax
	jne	.Lrow_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
