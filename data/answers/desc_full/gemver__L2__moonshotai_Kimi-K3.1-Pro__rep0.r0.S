	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	# Integer arguments:
	#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# Floating-point arguments:
	#   xmm0 = alpha, xmm1 = beta
	# Stack arguments after establishing rbp:
	#   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = u1
	movq	%rcx, %r15		# r15 = v1
	movq	%r8,  %rbx		# rbx = u2
					# r9  = v2

	movq	%r12, %r10
	andq	$-4, %r10		# r10 = largest multiple of 4 <= n

	# ---------------------------------------------------------------
	# A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------

	movq	%r13, %rsi		# rsi = current A row
	xorl	%edi, %edi		# i = 0

.LA_row:
	cmpq	%r12, %rdi
	jge	.LA_done

	vbroadcastsd	(%r14,%rdi,8), %ymm2	# u1[i]
	vbroadcastsd	(%rbx,%rdi,8), %ymm3	# u2[i]
	xorl	%edx, %edx			# j = 0

.LA_vector:
	cmpq	%r10, %rdx
	jae	.LA_scalar

	vmovupd	(%r15,%rdx,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4	# u1[i] * v1[j:j+3]

	vmovupd	(%rsi,%rdx,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4	# A + first update

	vmovupd	(%r9,%rdx,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5	# u2[i] * v2[j:j+3]
	vaddpd	%ymm5, %ymm4, %ymm4

	vmovupd	%ymm4, (%rsi,%rdx,8)
	addq	$4, %rdx
	jmp	.LA_vector

.LA_scalar:
	cmpq	%r12, %rdx
	jae	.LA_next_row

	vmovsd	(%r15,%rdx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%rsi,%rdx,8), %xmm4, %xmm4

	vmovsd	(%r9,%rdx,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	vmovsd	%xmm4, (%rsi,%rdx,8)
	incq	%rdx
	jmp	.LA_scalar

.LA_next_row:
	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	jmp	.LA_row

.LA_done:
	# ---------------------------------------------------------------
	# x += beta * A^T * y
	#
	# Process one row of A at a time.  For row i, add
	# (beta*y[i]) * A[i,j] to x[j], for every j.
	# ---------------------------------------------------------------

	movq	24(%rbp), %r14		# r14 = x
	movq	32(%rbp), %r15		# r15 = y
	movq	40(%rbp), %rbx		# rbx = z

	movq	%r13, %rsi		# current A row
	xorl	%edi, %edi		# i = 0

.LX_row:
	cmpq	%r12, %rdi
	jge	.LX_rows_done

	vmulsd	(%r15,%rdi,8), %xmm1, %xmm2	# beta * y[i]
	vbroadcastsd	%xmm2, %ymm4
	xorl	%edx, %edx			# j = 0

.LX_vector:
	cmpq	%r10, %rdx
	jae	.LX_scalar

	vmovupd	(%rsi,%rdx,8), %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3
	vmovupd	(%r14,%rdx,8), %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%r14,%rdx,8)

	addq	$4, %rdx
	jmp	.LX_vector

.LX_scalar:
	cmpq	%r12, %rdx
	jae	.LX_next_row

	vmovsd	(%rsi,%rdx,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r14,%rdx,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rdx,8)

	incq	%rdx
	jmp	.LX_scalar

.LX_next_row:
	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	jmp	.LX_row

.LX_rows_done:
	# x += z
	xorl	%edx, %edx

.LX_z_vector:
	cmpq	%r10, %rdx
	jae	.LX_z_scalar

	vmovupd	(%r14,%rdx,8), %ymm2
	vmovupd	(%rbx,%rdx,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rdx,8)

	addq	$4, %rdx
	jmp	.LX_z_vector

.LX_z_scalar:
	cmpq	%r12, %rdx
	jae	.LX_done

	vmovsd	(%r14,%rdx,8), %xmm2
	vaddsd	(%rbx,%rdx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rdx,8)

	incq	%rdx
	jmp	.LX_z_scalar

.LX_done:
	# ---------------------------------------------------------------
	# w[i] += alpha * dot(A[i,:], x)
	# ---------------------------------------------------------------

	movq	16(%rbp), %r15		# r15 = w
	movq	%r13, %rsi		# current A row
	xorl	%edi, %edi		# i = 0

.LW_row:
	cmpq	%r12, %rdi
	jge	.LW_done

	vxorpd	%ymm2, %ymm2, %ymm2	# four dot-product accumulators
	xorl	%edx, %edx		# j = 0

.LW_vector:
	cmpq	%r10, %rdx
	jae	.LW_reduce

	vmovupd	(%rsi,%rdx,8), %ymm3
	vmovupd	(%r14,%rdx,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rdx
	jmp	.LW_vector

.LW_reduce:
	# Reduce the four 64-bit lanes to xmm2[0].
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.LW_scalar:
	cmpq	%r12, %rdx
	jae	.LW_store

	vmovsd	(%rsi,%rdx,8), %xmm3
	vmulsd	(%r14,%rdx,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rdx
	jmp	.LW_scalar

.LW_store:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot product
	vaddsd	(%r15,%rdi,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rdi,8)

	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	jmp	.LW_row

.LW_done:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
