	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	andq	$-32, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rcx, %r14
	movsd	%xmm0, -8(%rsp)

	movq	%r12, %rax
	salq	$3, %rax
	addq	$16, %rax
	leaq	31(%rax), %rax
	andq	$-32, %rax
	subq	%rax, %rsp
	movq	%rsp, %r15

	movsd	-8(%rbp), %xmm15

	movq	$-1, %r10
	movq	%r15, %r11

.Lc_loop:
	leaq	1(%r10), %rax
	salq	$3, %rax
	leaq	(%rax, %rax, 6), %rax
	addq	%r13, %rax

	movsd	0(%rax), %xmm0
	movsd	32(%rax), %xmm1
	movsd	40(%rax), %xmm2

	movsd	%xmm0, %xmm3
	comisd	%xmm15, %xmm0
	jb	.Lc_use_tiny
	movsd	%xmm0, %xmm3
	jmp	.Lc_denom
.Lc_use_tiny:
	movsd	%xmm15, %xmm3
.Lc_denom:
	mulsd	%xmm1, %xmm2
	divsd	%xmm3, %xmm2
	sqrtsd	%xmm2, %xmm2
	movsd	%xmm2, (%r11)
	addq	$8, %r11
	addq	$1, %r10
	cmpq	%r12, %r10
	jle	.Lc_loop

	movq	$0, %r10

.Lshock_loop:
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r13, %rax

	movsd	32(%rax), %xmm0
	movsd	88(%rax), %xmm1
	movsd	144(%rax), %xmm2
	movsd	8(%rax), %xmm3
	movsd	120(%rax), %xmm4

	movq	%r10, %rax
	salq	$3, %rax
	addq	%r15, %rax
	movsd	0(%rax), %xmm5
	movsd	8(%rax), %xmm6
	movsd	16(%rax), %xmm7

	minsd	%xmm1, %xmm0
	minsd	%xmm2, %xmm0
	movsd	%xmm0, %xmm8

	minsd	%xmm6, %xmm5
	minsd	%xmm7, %xmm5

	subsd	%xmm3, %xmm4
	movsd	.Lconst_half, %xmm9
	mulsd	%xmm9, %xmm4

	movsd	%xmm2, %xmm10
	movsd	%xmm0, %xmm11
	subsd	%xmm11, %xmm10
	movsd	.Lconst_half, %xmm9
	mulsd	%xmm9, %xmm10
	andpd	.Lconst_pos_mask, %xmm10

	movsd	.Lconst_half, %xmm9
	mulsd	%xmm8, %xmm9

	comisd	%xmm9, %xmm10
	jb	.Lshock_set_zero
	comisd	%xmm5, %xmm4
	# We need: -(0.1*cmin) >= div
	# Compute -0.1*cmin
	movsd	%xmm5, %xmm12
	movsd	.Lconst_tenth, %xmm13
	mulsd	%xmm13, %xmm12
	andpd	.Lconst_neg_mask, %xmm12

	comisd	%xmm12, %xmm4
	jae	.Lshock_set_one
	jmp	.Lshock_set_zero

.Lshock_set_zero:
	movq	$0, (%r14)
	jmp	.Lshock_next

.Lshock_set_one:
	movq	$1, (%r14)

.Lshock_next:
	addq	$8, %r14
	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lshock_loop

	leave
	ret

	.section .rodata
.Lconst_half:
	.quad	0x3FE0000000000000
.Lconst_tenth:
	.quad	0x3FB999999999999A
.Lconst_pos_mask:
	.quad	0x3FF0000000000000
	.quad	0x3FF0000000000000
.Lconst_neg_mask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000

	.size spark_shockdetect, .-spark_shockdetect
