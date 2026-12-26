	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
	pushq	%rbx
	pushq	%r12

	vzeroupper

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in all 4 lanes
						# (xmm0 low lane keeps alpha for the tails)

	movq	%rsi, %r12
	andq	$-4, %r12			# r12 = n & ~3 : elements done in the vector loops

	movq	%rcx, %r8			# r8 = &B[0][0]  (row i of B)
	xorl	%r9d, %r9d			# i = 0

	.p2align 4
.Lrow:
	cmpq	%rdi, %r9			# i < m ?
	jge	.Ldone

	# rax = &A[i+1][i] = A + 8*((i+1)*m + i)
	movq	%r9, %r11
	imulq	%rdi, %r11			# r11 = i*m
	leaq	(%rdx,%r11,8), %rax		# A + 8*i*m
	leaq	(%rax,%rdi,8), %rax		# + 8*m
	leaq	(%rax,%r9,8), %rax		# + 8*i

	leaq	1(%r9), %r11			# k = i+1
	leaq	(%r8,%rsi,8), %r10		# r10 = &B[i+1][0]

	.p2align 4
.Lk:
	cmpq	%rdi, %r11			# k < m ?
	jge	.Lscale

	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i] broadcast (4 lanes)

	xorq	%rbx, %rbx			# j = 0
	.p2align 4
.Lkvec:
	cmpq	%r12, %rbx
	jge	.Lkscal
	vmovupd	(%r8,%rbx,8), %ymm3		# B[i][j..j+3]
	vmovupd	(%r10,%rbx,8), %ymm4		# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lkvec

.Lkscal:
	movq	%r12, %rbx			# scalar tail: j = n mod 4 part
.Lkscal_loop:
	cmpq	%rsi, %rbx
	jge	.Lknext
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r8,%rbx,8), %xmm4, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lkscal_loop

.Lknext:
	incq	%r11				# ++k
	leaq	(%r10,%rsi,8), %r10		# next row of B
	leaq	(%rax,%rdi,8), %rax		# next row of the A column
	jmp	.Lk

.Lscale:
	xorq	%rbx, %rbx
	.p2align 4
.Lsvec:
	cmpq	%r12, %rbx
	jge	.Lsscal
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3		# B[i][j..j+3] *= alpha
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lsvec

.Lsscal:
	movq	%r12, %rbx
.Lsscal_loop:
	cmpq	%rsi, %rbx
	jge	.Lrow_next
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lsscal_loop

.Lrow_next:
	incq	%r9				# ++i
	leaq	(%r8,%rsi,8), %r8		# next row of B
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
