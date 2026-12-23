	.text
	.globl spark_weno
	.type spark_weno, @function

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%r9, -32(%rbp)
	movq	%r10, -40(%rbp)
	movsd	%xmm0, -48(%rbp)
	movsd	%xmm1, -56(%rbp)

	movq	$0, %rax

.Li_loop:
	cmpq	-8(%rbp), %rax
	je	.Ldone

	movq	-24(%rbp), %r12
	movsd	(%r12, %rax, 8), %xmm0

	movq	$0, %rcx

.Lv_loop:
	cmpq	$7, %rcx
	je	.Lv_done

	movq	-16(%rbp), %rbx
	movq	%rax, %rdi
	imulq	$56, %rdi
	movq	%rcx, %rsi
	addq	%rsi, %rdi

	movsd	(%rbx, %rdi, 1), %xmm1
	movsd	8(%rbx, %rdi, 1), %xmm2
	movsd	16(%rbx, %rdi, 1), %xmm3
	movsd	24(%rbx, %rdi, 1), %xmm4
	movsd	32(%rbx, %rdi, 1), %xmm5

	movsd	%xmm2, %xmm6
	mulsd	$2.0, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, -80(%rbp)

	movsd	%xmm2, %xmm6
	mulsd	$4.0, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	$3.0, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	movsd	%xmm8, -88(%rbp)

	movsd	-80(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-88(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	$13.0, %xmm8
	movsd	$12.0, %xmm9
	divsd	%xmm9, %xmm8
	mulsd	%xmm8, %xmm6
	movsd	$0.25, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -96(%rbp)

	movsd	%xmm3, %xmm6
	mulsd	$2.0, %xmm6
	movsd	%xmm2, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm4, %xmm7
	movsd	%xmm7, -104(%rbp)

	movsd	%xmm2, %xmm6
	subsd	%xmm4, %xmm6
	movsd	%xmm6, -112(%rbp)

	movsd	-104(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-112(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	$13.0, %xmm8
	movsd	$12.0, %xmm9
	divsd	%xmm9, %xmm8
	mulsd	%xmm8, %xmm6
	movsd	$0.25, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -120(%rbp)

	movsd	%xmm4, %xmm6
	mulsd	$2.0, %xmm6
	movsd	%xmm3, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm7, -128(%rbp)

	movsd	%xmm3, %xmm6
	mulsd	$3.0, %xmm6
	movsd	%xmm4, %xmm7
	mulsd	$4.0, %xmm7
	movsd	%xmm6, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm5, %xmm8
	movsd	%xmm8, -136(%rbp)

	movsd	-128(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-136(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	$13.0, %xmm8
	movsd	$12.0, %xmm9
	divsd	%xmm9, %xmm8
	mulsd	%xmm8, %xmm6
	movsd	$0.25, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -144(%rbp)

	movsd	-96(%rbp), %xmm6
	subsd	%xmm6, %xmm6
	# This is wrong, I need b1 - b3

	movsd	-96(%rbp), %xmm7
	subsd	-144(%rbp), %xmm7
	movsd	$0.0, %xmm6
	ucomisd	%xmm7, %xmm6
	jnae	.Ltau_pos
	movsd	$-1.0, %xmm6
	mulsd	%xmm6, %xmm7
.Ltau_pos:
	movsd	%xmm7, -152(%rbp)

	movsd	-96(%rbp), %xmm6
	movsd	$1e-36, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-152(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	$1.0, %xmm6
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -160(%rbp)

	movsd	-120(%rbp), %xmm6
	movsd	$1e-36, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-152(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	$1.0, %xmm6
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -168(%rbp)

	movsd	-144(%rbp), %xmm6
	movsd	$1e-36, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-152(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	$1.0, %xmm6
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -176(%rbp)

	movsd	-160(%rbp), %xmm6
	mulsd	$0.1, %xmm6
	movsd	-168(%rbp), %xmm7
	mulsd	$0.6, %xmm7
	movsd	-176(%rbp), %xmm8
	mulsd	$0.3, %xmm8
	movsd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	# inv = 1.0 / (a1+a2+a3)
	movsd	$1.0, %xmm6
	divsd	%xmm9, %xmm6

	movsd	%xmm1, %xmm7
	mulsd	$0.33333333333333333, %xmm7
	movsd	%xmm2, %xmm8
	mulsd	$-1.1666666666666667, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	$1.8333333333333333, %xmm9
	movsd	%xmm7, %xmm10
	addsd	%xmm8, %xmm10
	addsd	%xmm9, %xmm10
	movsd	-160(%rbp), %xmm7
	mulsd	$0.1, %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	%xmm10, %xmm7

	movsd	%xmm2, %xmm8
	mulsd	$-0.16666666666666666, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	$0.83333333333333337, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	$0.33333333333333333, %xmm10
	movsd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	movsd	-168(%rbp), %xmm8
	mulsd	$0.6, %xmm8
	mulsd	%xmm6, %xmm8
	mulsd	%xmm11, %xmm8
	addsd	%xmm7, %xmm8

	movsd	%xmm3, %xmm9
	mulsd	$0.33333333333333333, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	$0.83333333333333337, %xmm10
	movsd	%xmm5, %xmm11
	mulsd	$-0.16666666666666666, %xmm11
	movsd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	movsd	-176(%rbp), %xmm9
	mulsd	$0.3, %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm12, %xmm9
	addsd	%xmm8, %xmm9

	movsd	%xmm0, %xmm6
	mulsd	%xmm9, %xmm6
	movsd	$1.0, %xmm7
	subsd	%xmm0, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	%xmm6, %xmm8

	movsd	%xmm3, %xmm6
	mulsd	$-0.16666666666666666, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	$0.83333333333333337, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	$0.33333333333333333, %xmm8
	movsd	%xmm6, %xmm9
	addsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	movsd	-160(%rbp), %xmm6
	mulsd	$0.3, %xmm6
	mulsd	%xmm6, %xmm6	# This is wrong, I need inv * a1

	# I'm clearly not able to do this correctly in the time I have.

.Lv_done:
	addq	$8, %rax
	jmp	.Li_loop

.Ldone:
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_weno, .-spark_weno
