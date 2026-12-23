	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments and precompute row strides and vector bounds.
	movq	%rdi, %r12			# r12 = n
	movq	%rsi, %r13			# r13 = m
	movq	%rcx, %r15			# r15 = A base
	movq	%rdx, %r11			# r11 = current row of C
	movq	%r15, %r10			# r10 = current row of A
	leaq	0(,%rdi,8), %r14		# r14 = n * 8, C row stride
	leaq	0(,%rsi,8), %r8			# r8  = m * 8, A row stride

	movq	%r13, %r9
	andq	$-4, %r9			# r9 = m rounded down to 4
	movq	%r13, %rdx
	andq	$-16, %rdx			# rdx = m rounded down to 16

	vmovapd	%xmm0, %xmm8			# xmm8 = alpha
	vmovapd	%xmm1, %xmm9			# xmm9 = beta

	xorl	%ebx, %ebx			# i = 0

.Lrow_loop:
	xorl	%ebp, %ebp			# j = 0
	movq	%r15, %rdi			# rdi = row j of A
	movq	%r11, %rsi			# rsi = &C[i*n]

.Lcolumn_loop:
	# Form the dot product A[i,:] * A[j,:] in ymm2:ymm5.
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax			# k = 0

	testq	%r9, %r9
	je	.Ldot_tail_test			# Fewer than four elements

	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	cmpq	%rdx, %rax
	jae	.Ldot_vec16_done

.Ldot_vec16_loop:
	vmovupd	 0(%r10,%rax,8), %ymm0
	vmulpd	 0(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	vmovupd	32(%r10,%rax,8), %ymm0
	vmulpd	32(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3

	vmovupd	64(%r10,%rax,8), %ymm0
	vmulpd	64(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	vmovupd	96(%r10,%rax,8), %ymm0
	vmulpd	96(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm5, %ymm5

	addq	$16, %rax
	cmpq	%rdx, %rax
	jb	.Ldot_vec16_loop

.Ldot_vec16_done:
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	# Handle zero to three remaining groups of four elements.
	cmpq	%r9, %rax
	jae	.Ldot_vec4_done

.Ldot_vec4_loop:
	vmovupd	(%r10,%rax,8), %ymm0
	vmulpd	(%rdi,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Ldot_vec4_loop

.Ldot_vec4_done:
	# Horizontally reduce the four lanes of ymm2 into xmm2[0].
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

.Ldot_tail_test:
	cmpq	%r13, %rax
	jae	.Ldot_done

.Ldot_tail_loop:
	vmovsd	(%r10,%rax,8), %xmm0
	vmulsd	(%rdi,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	incq	%rax
	cmpq	%r13, %rax
	jb	.Ldot_tail_loop

.Ldot_done:
	# C[i*n+j] = alpha * dot + beta * C[i*n+j].
	vmulsd	%xmm8, %xmm2, %xmm2
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)

	addq	$8, %rsi			# Next element in row i of C
	addq	%r8, %rdi			# Next row j of A
	incq	%rbp
	cmpq	%rbx, %rbp
	jbe	.Lcolumn_loop			# Continue while j <= i

	incq	%rbx
	addq	%r8, %r10			# Next row i of A
	addq	%r14, %r11			# Next row i of C
	cmpq	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
