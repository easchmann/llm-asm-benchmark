	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	movq	48(%rsp), %r12		# w
	movq	56(%rsp), %r13		# x
	movq	64(%rsp), %r14		# y
	movq	72(%rsp), %r15		# z

	# Broadcast alpha into ymm2 and beta into ymm3
	vmovddup %xmm0, %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm2
	vmovddup %xmm1, %xmm3
	vinsertf128 $1, %xmm3, %ymm3, %ymm3

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4

	# ---------------------------------------------------------------
	# Fused phases 1 and 2:
	#   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	#   x[j]    += beta * y[i] * A[i][j]   (uses the updated A)
	# ---------------------------------------------------------------
	xorl	%ebx, %ebx		# i = 0
	movq	%rsi, %r10		# r10 = &A[i][0]
.Lrow:
	cmpq	%rdi, %rbx
	jge	.Laddz
	vbroadcastsd (%rdx,%rbx,8), %ymm4	# u1[i]
	vbroadcastsd (%r8,%rbx,8), %ymm5	# u2[i]
	vbroadcastsd (%r14,%rbx,8), %ymm7	# y[i]
	vmulpd	%ymm3, %ymm7, %ymm7		# ymm7 = beta*y[i] (all lanes)
	xorl	%r11d, %r11d			# j = 0
.Lrowvec:
	cmpq	%rax, %r11
	jge	.Lrowtail
	vmovupd	(%r10,%r11,8), %ymm0		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm1		# v1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r9,%r11,8), %ymm1		# v2
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%r11,8)		# store updated A row chunk
	vmovupd	(%r13,%r11,8), %ymm1		# x
	vmulpd	%ymm7, %ymm0, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%r11,8)		# x += beta*y[i]*A[i][j]
	addq	$4, %r11
	jmp	.Lrowvec
.Lrowtail:
	cmpq	%rdi, %r11
	jge	.Lrownext
	vmovsd	(%r10,%r11,8), %xmm0
	vmovsd	(%rcx,%r11,8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r9,%r11,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%r11,8)
	vmovsd	(%r13,%r11,8), %xmm1
	vmulsd	%xmm7, %xmm0, %xmm6
	vaddsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%r11,8)
	incq	%r11
	jmp	.Lrowtail
.Lrownext:
	incq	%rbx
	leaq	(%r10,%rdi,8), %r10		# next row of A
	jmp	.Lrow

	# ---------------------------------------------------------------
	# x += z
	# ---------------------------------------------------------------
.Laddz:
	xorl	%r11d, %r11d
.Lzvec:
	cmpq	%rax, %r11
	jge	.Lztail
	vmovupd	(%r15,%r11,8), %ymm0
	vaddpd	(%r13,%r11,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r11,8)
	addq	$4, %r11
	jmp	.Lzvec
.Lztail:
	cmpq	%rdi, %r11
	jge	.Lphase3
	vmovsd	(%r15,%r11,8), %xmm0
	vaddsd	(%r13,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r11,8)
	incq	%r11
	jmp	.Lztail

	# ---------------------------------------------------------------
	# Phase 3: w[i] += alpha * dot(A[i][:], x)
	# ---------------------------------------------------------------
.Lphase3:
	xorl	%ebx, %ebx		# i = 0
	movq	%rsi, %r10		# r10 = &A[i][0]
.Lp3row:
	cmpq	%rdi, %rbx
	jge	.Ldone
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator
	xorl	%r11d, %r11d			# j = 0
.Lp3vec:
	cmpq	%rax, %r11
	jge	.Lp3sum
	vmovupd	(%r10,%r11,8), %ymm1
	vmulpd	(%r13,%r11,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Lp3vec
.Lp3sum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = horizontal sum
.Lp3tail:
	cmpq	%rdi, %r11
	jge	.Lp3store
	vmovsd	(%r10,%r11,8), %xmm1
	vmulsd	(%r13,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Lp3tail
.Lp3store:
	vmulsd	%xmm2, %xmm0, %xmm0		# alpha * dot
	vaddsd	(%r12,%rbx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rbx,8)
	incq	%rbx
	leaq	(%r10,%rdi,8), %r10		# next row of A
	jmp	.Lp3row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
