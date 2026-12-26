	.text
	.p2align	4
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Stack arguments, after the five pushes.
	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %r12		# y
	movq	72(%rsp), %r13		# z

	movq	%rsi, %r14		# Save the original address of A.
	movq	%rdi, %r15
	andq	$-4, %r15		# Number of elements handled by vectors.

	# Update A and simultaneously accumulate
	# x[j] += beta * y[i] * A_new[i*n+j].
	xorl	%ebx, %ebx		# i = 0

.Lrow_update:
	vbroadcastsd	(%rdx,%rbx,8), %ymm8	# u1[i]
	vbroadcastsd	(%r8,%rbx,8), %ymm9	# u2[i]
	vmulsd	(%r12,%rbx,8), %xmm1, %xmm10
	vbroadcastsd	%xmm10, %ymm10		# beta * y[i]

	xorl	%eax, %eax		# j = 0

.Lupdate_vector_test:
	cmpq	%r15, %rax
	jae	.Lupdate_scalar_test

	vmovupd	(%rcx,%rax,8), %ymm2
	vmovupd	(%r9,%rax,8), %ymm3
	vmovupd	(%rsi,%rax,8), %ymm4

	vmulpd	%ymm8, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax,8)

	vmovupd	(%r11,%rax,8), %ymm5
	vmulpd	%ymm10, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.Lupdate_vector_test

.Lupdate_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lnext_update_row

	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm9, %xmm3, %xmm3

	vmovsd	(%rsi,%rax,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax,8)

	vmovsd	(%r11,%rax,8), %xmm5
	vmulsd	%xmm10, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)

	incq	%rax
	jmp	.Lupdate_scalar_test

.Lnext_update_row:
	leaq	(%rsi,%rdi,8), %rsi
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lrow_update

	# Finish the x update: x += z.
	xorl	%eax, %eax

.Ladd_z_vector_test:
	cmpq	%r15, %rax
	jae	.Ladd_z_scalar_test

	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r13,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.Ladd_z_vector_test

.Ladd_z_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lstart_w

	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)

	incq	%rax
	jmp	.Ladd_z_scalar_test

	# Compute w[i] += alpha * dot(A[i,:], x).
.Lstart_w:
	movq	%r14, %rsi
	xorl	%ebx, %ebx

.Lw_row:
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax

.Lw_vector_test:
	cmpq	%r15, %rax
	jae	.Lw_horizontal_sum

	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	(%r11,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	addq	$4, %rax
	jmp	.Lw_vector_test

.Lw_horizontal_sum:
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

.Lw_scalar_test:
	cmpq	%rdi, %rax
	jae	.Lw_finish

	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	(%r11,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	incq	%rax
	jmp	.Lw_scalar_test

.Lw_finish:
	vmulsd	%xmm4, %xmm0, %xmm2
	vaddsd	(%r10,%rbx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rbx,8)

	leaq	(%rsi,%rdi,8), %rsi
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lw_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
