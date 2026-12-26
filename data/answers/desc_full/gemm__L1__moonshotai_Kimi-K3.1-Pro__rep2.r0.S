	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# Remaining rows
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# Current C row
	movq	%r8,  %rbx		# Current A row

	vbroadcastsd	%xmm1, %ymm2	# Four copies of beta

.Lrow_loop:
	# Scale the current C row by beta.
	movq	%r15, %rdi
	movq	%r13, %rsi
	cmpq	$4, %rsi
	jb	.Lscale_tail

.Lscale_vector:
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lscale_vector

.Lscale_tail:
	testq	%rsi, %rsi
	jz	.Lscale_done

.Lscale_scalar:
	vmovsd	(%rdi), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lscale_scalar

.Lscale_done:
	movq	%r9, %r11		# Current B row
	xorl	%r10d, %r10d		# k = 0

.Lk_loop:
	# Form alpha * A[i][k] once for this k.
	vmovsd	(%rbx,%r10,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vbroadcastsd	%xmm4, %ymm5

	movq	%r15, %rdi		# Current C element
	movq	%r13, %rsi		# Remaining columns
	cmpq	$4, %rsi
	jb	.Lupdate_tail

.Lupdate_vector:
	vmovupd	(%r11), %ymm6
	vmovupd	(%rdi), %ymm7
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%rdi)
	addq	$32, %r11
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lupdate_vector

.Lupdate_tail:
	testq	%rsi, %rsi
	jz	.Lupdate_done

.Lupdate_scalar:
	vmovsd	(%r11), %xmm6
	vmovsd	(%rdi), %xmm7
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm7, (%rdi)
	addq	$8, %r11
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lupdate_scalar

.Lupdate_done:
	incq	%r10
	cmpq	%r14, %r10
	jne	.Lk_loop

	# Advance to the next rows of C and A.
	leaq	(%r15,%r13,8), %r15
	leaq	(%rbx,%r14,8), %rbx
	decq	%r12
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
