	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Integer/pointer arguments:
	#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# Floating-point arguments:
	#   xmm0 = alpha, xmm1 = beta
	# Stack arguments, relative to the new rbp:
	#   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %rbx		# rbx = A
	movq	%rdx, %r13		# r13 = current u1 element
	movq	%rcx, %r14		# r14 = v1
	movq	%r8, %r15		# r15 = current u2 element

	movq	%r12, %r11
	andq	$-4, %r11		# r11 = largest multiple of 4 <= n

	#
	# A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
	#
	movq	%rbx, %rsi		# rsi = current A row
	xorl	%edi, %edi		# i = 0

.Lupdate_A_rows:
	vbroadcastsd	(%r13), %ymm2	# u1[i]
	vbroadcastsd	(%r15), %ymm3	# u2[i]
	xorl	%ecx, %ecx		# j = 0

.Lupdate_A_vector_test:
	cmpq	%r11, %rcx
	jae	.Lupdate_A_scalar_test

	vmovupd	(%r14,%rcx,8), %ymm4
	vmovupd	(%r9,%rcx,8), %ymm5
	vmovupd	(%rsi,%rcx,8), %ymm6

	vmulpd	%ymm4, %ymm2, %ymm4	# u1[i] * v1[j:j+3]
	vmulpd	%ymm5, %ymm3, %ymm5	# u2[i] * v2[j:j+3]
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6

	vmovupd	%ymm6, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lupdate_A_vector_test

.Lupdate_A_scalar_test:
	cmpq	%r12, %rcx
	jae	.Lupdate_A_row_done

	vmovsd	(%r13), %xmm2
	vmulsd	(%r14,%rcx,8), %xmm2, %xmm2
	vaddsd	(%rsi,%rcx,8), %xmm2, %xmm2

	vmovsd	(%r15), %xmm3
	vmulsd	(%r9,%rcx,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmovsd	%xmm2, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lupdate_A_scalar_test

.Lupdate_A_row_done:
	leaq	(%rsi,%r12,8), %rsi	# next A row
	addq	$8, %r13
	addq	$8, %r15
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lupdate_A_rows

	#
	# Form x = x + beta*A^T*y + z.
	#
	# First perform x = x + z.  The subsequent row-oriented traversal
	# adds beta*y[i]*A[i,j] to x[j], accumulating A^T*y.
	#
	movq	24(%rbp), %r13		# r13 = x
	movq	32(%rbp), %r14		# r14 = y
	movq	40(%rbp), %r15		# r15 = z
	xorl	%ecx, %ecx

.Ladd_z_vector_test:
	cmpq	%r11, %rcx
	jae	.Ladd_z_scalar_test

	vmovupd	(%r13,%rcx,8), %ymm2
	vaddpd	(%r15,%rcx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rcx,8)
	addq	$4, %rcx
	jmp	.Ladd_z_vector_test

.Ladd_z_scalar_test:
	cmpq	%r12, %rcx
	jae	.Ladd_z_done

	vmovsd	(%r13,%rcx,8), %xmm2
	vaddsd	(%r15,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rcx,8)
	incq	%rcx
	jmp	.Ladd_z_scalar_test

.Ladd_z_done:
	movq	%rbx, %rsi		# rsi = current A row
	xorl	%edi, %edi		# i = 0

.Lupdate_x_rows:
	vmovsd	(%r14,%rdi,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	# beta * y[i]
	vbroadcastsd	%xmm2, %ymm2
	xorl	%ecx, %ecx		# j = 0

.Lupdate_x_vector_test:
	cmpq	%r11, %rcx
	jae	.Lupdate_x_scalar_test

	vmovupd	(%rsi,%rcx,8), %ymm3
	vmovupd	(%r13,%rcx,8), %ymm4
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rcx,8)

	addq	$4, %rcx
	jmp	.Lupdate_x_vector_test

.Lupdate_x_scalar_test:
	cmpq	%r12, %rcx
	jae	.Lupdate_x_row_done

	vmovsd	(%rsi,%rcx,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r13,%rcx,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rcx,8)

	incq	%rcx
	jmp	.Lupdate_x_scalar_test

.Lupdate_x_row_done:
	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lupdate_x_rows

	#
	# w[i] = w[i] + alpha * dot(A[i,:], x)
	#
	movq	16(%rbp), %r14		# r14 = w
	movq	%rbx, %rsi		# rsi = current A row
	xorl	%edi, %edi		# i = 0

.Lupdate_w_rows:
	vxorpd	%ymm3, %ymm3, %ymm3	# four partial dot products
	xorl	%ecx, %ecx		# j = 0

.Ldot_vector_test:
	cmpq	%r11, %rcx
	jae	.Ldot_vector_done

	vmovupd	(%rsi,%rcx,8), %ymm4
	vmulpd	(%r13,%rcx,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$4, %rcx
	jmp	.Ldot_vector_test

.Ldot_vector_done:
	# Reduce the four vector lanes to the low element of xmm3.
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Ldot_scalar_test:
	cmpq	%r12, %rcx
	jae	.Ldot_done

	vmovsd	(%rsi,%rcx,8), %xmm4
	vmulsd	(%r13,%rcx,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%rcx
	jmp	.Ldot_scalar_test

.Ldot_done:
	vmulsd	%xmm0, %xmm3, %xmm3	# alpha * dot product
	vaddsd	(%r14,%rdi,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rdi,8)

	leaq	(%rsi,%r12,8), %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lupdate_w_rows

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
