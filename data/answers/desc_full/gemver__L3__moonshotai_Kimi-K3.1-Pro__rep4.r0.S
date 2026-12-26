	.text
	.p2align	4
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

	# Stack arguments: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z.
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# A
	movq	24(%rbp), %r14		# x
	movq	16(%rbp), %r15		# w
	movq	%r12, %rbx
	andq	$-4, %rbx		# largest multiple of 4 not exceeding n

	vbroadcastsd	%xmm0, %ymm15	# alpha
	vbroadcastsd	%xmm1, %ymm14	# beta

	# A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	# rdx=u1, rcx=v1, r8=u2, r9=v2.
	xorl	%r10d, %r10d		# i
	movq	%r13, %r11		# current row of A
.Lgemver_a_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm4
	vbroadcastsd	(%r8,%r10,8), %ymm5
	xorl	%esi, %esi		# j

.Lgemver_a_vector_test:
	cmpq	%rbx, %rsi
	jae	.Lgemver_a_scalar_test
	vmovupd	(%rcx,%rsi,8), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%r9,%rsi,8), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r11,%rsi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rsi,8)
	addq	$4, %rsi
	jmp	.Lgemver_a_vector_test

.Lgemver_a_scalar_test:
	cmpq	%r12, %rsi
	jae	.Lgemver_a_next_row
	vmovsd	(%rcx,%rsi,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r9,%rsi,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	(%r11,%rsi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rsi,8)
	incq	%rsi
	jmp	.Lgemver_a_scalar_test

.Lgemver_a_next_row:
	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lgemver_a_row

	# Accumulate beta*A^T*y into x, one row of A at a time.
	movq	32(%rbp), %rdi		# y
	xorl	%r10d, %r10d
	movq	%r13, %r11
.Lgemver_x_row:
	vmovsd	(%rdi,%r10,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm6	# beta*y[i]
	xorl	%esi, %esi

.Lgemver_x_vector_test:
	cmpq	%rbx, %rsi
	jae	.Lgemver_x_scalar_test
	vmovupd	(%r11,%rsi,8), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vmovupd	(%r14,%rsi,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rsi,8)
	addq	$4, %rsi
	jmp	.Lgemver_x_vector_test

.Lgemver_x_scalar_test:
	cmpq	%r12, %rsi
	jae	.Lgemver_x_next_row
	vmovsd	(%r11,%rsi,8), %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vaddsd	(%r14,%rsi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rsi,8)
	incq	%rsi
	jmp	.Lgemver_x_scalar_test

.Lgemver_x_next_row:
	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lgemver_x_row

	# x += z.
	movq	40(%rbp), %rdi		# z
	xorl	%esi, %esi
.Lgemver_z_vector_test:
	cmpq	%rbx, %rsi
	jae	.Lgemver_z_scalar_test
	vmovupd	(%r14,%rsi,8), %ymm0
	vaddpd	(%rdi,%rsi,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rsi,8)
	addq	$4, %rsi
	jmp	.Lgemver_z_vector_test

.Lgemver_z_scalar_test:
	cmpq	%r12, %rsi
	jae	.Lgemver_w_setup
	vmovsd	(%r14,%rsi,8), %xmm0
	vaddsd	(%rdi,%rsi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rsi,8)
	incq	%rsi
	jmp	.Lgemver_z_scalar_test

	# w[i] += alpha * dot(A[i,:], x).
.Lgemver_w_setup:
	xorl	%r10d, %r10d
	movq	%r13, %r11
.Lgemver_w_row:
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%esi, %esi

.Lgemver_w_vector_test:
	cmpq	%rbx, %rsi
	jae	.Lgemver_w_reduce
	vmovupd	(%r11,%rsi,8), %ymm0
	vmulpd	(%r14,%rsi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	addq	$4, %rsi
	jmp	.Lgemver_w_vector_test

.Lgemver_w_reduce:
	vextractf128	$1, %ymm4, %xmm1
	vaddpd	%xmm1, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4

.Lgemver_w_scalar_test:
	cmpq	%r12, %rsi
	jae	.Lgemver_w_finish
	vmovsd	(%r11,%rsi,8), %xmm0
	vmulsd	(%r14,%rsi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	incq	%rsi
	jmp	.Lgemver_w_scalar_test

.Lgemver_w_finish:
	vmulsd	%xmm15, %xmm4, %xmm4
	vmovsd	(%r15,%r10,8), %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%r10,8)

	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lgemver_w_row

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
