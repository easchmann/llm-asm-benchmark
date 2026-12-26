	.file	"spark_riemann.S"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10

	subq	$256, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r11
	movq	%r8,  %r15
	movq	%r10, %rbx

	movsd	(%r9), %xmm15

	movq	$0, %rcx

.Lloop:
	cmpq	%r12, %rcx
	jg	.Lend

	movq	%rcx, %rax
	imulq	$56, %rax
	addq	%r14, %rax
	movq	%rcx, %r8
	addq	$1, %r8
	imulq	$56, %r8
	addq	%r13, %r8

	movsd	(%rax),   0(%rsp)
	movsd	8(%rax),  8(%rsp)
	movsd	16(%rax), 16(%rsp)
	movsd	24(%rax), 24(%rsp)
	movsd	32(%rax), 32(%rsp)
	movsd	40(%rax), 40(%rsp)
	movsd	48(%rax), 48(%rsp)

	movsd	(%r8),    56(%rsp)
	movsd	8(%r8),   64(%rsp)
	movsd	16(%r8),  72(%rsp)
	movsd	24(%r8),  80(%rsp)
	movsd	32(%r8),  88(%rsp)
	movsd	40(%r8),  96(%rsp)
	movsd	48(%r8),  104(%rsp)

	movsd	0(%rsp), %xmm0
	movsd	32(%rsp), %xmm1
	movsd	56(%rsp), %xmm2
	movsd	88(%rsp), %xmm3

	movsd	%xmm15, %xmm4
	ucomisd	%xmm0, %xmm4
	jb	.Lzero
	ucomisd	%xmm1, %xmm4
	jb	.Lzero
	ucomisd	%xmm2, %xmm4
	jb	.Lzero
	ucomisd	%xmm3, %xmm4
	jb	.Lzero

	movsd	0(%rsp),   %xmm0
	movsd	8(%rsp),   %xmm1
	movsd	16(%rsp),  %xmm2
	movsd	24(%rsp),  %xmm3
	movsd	32(%rsp),  %xmm4
	movsd	40(%rsp),  %xmm5
	movsd	48(%rsp),  %xmm6

	movsd	56(%rsp),  %xmm7
	movsd	64(%rsp),  %xmm8
	movsd	72(%rsp),  %xmm9
	movsd	80(%rsp),  %xmm10
	movsd	88(%rsp),  %xmm11
	movsd	96(%rsp),  %xmm12
	movsd	104(%rsp), %xmm13

	movapd	%xmm5, %xmm14
	mulsd	%xmm4, %xmm14
	divsd	%xmm0, %xmm14
	sqrtsd	%xmm14, %xmm14

	movapd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15
	divsd	%xmm7, %xmm15
	sqrtsd	%xmm15, %xmm15

	movapd	%xmm1, %xmm0
	subsd	%xmm14, %xmm0
	movapd	%xmm8, %xmm1
	subsd	%xmm15, %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lsl_d
	movapd	%xmm1, %xmm0
.Lsl_d:
	movsd	%xmm0, 112(%rsp)

	movsd	8(%rsp), %xmm1
	addsd	%xmm14, %xmm1
	movsd	64(%rsp), %xmm2
	addsd	%xmm15, %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	.Lsr_d
	movapd	%xmm2, %xmm1
.Lsr_d:
	movsd	%xmm1, 120(%rsp)

	movapd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	movapd	%xmm2, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movapd	%xmm3, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%xmm0, %xmm14
	movsd	$0.5, %xmm15
	mulsd	%xmm15, %xmm14
	addsd	%xmm6, %xmm14
	movsd	%xmm14, 128(%rsp)

	movapd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm14
	movapd	%xmm9, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	movapd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%xmm7, %xmm14
	movsd	$0.5, %xmm15
	mulsd	%xmm15, %xmm14
	addsd	%xmm13, %xmm14
	movsd	%xmm14, 136(%rsp)

	movapd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14
	movsd	%xmm14, 144(%rsp)

	movapd	%xmm1, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	%xmm0, %xmm14
	addsd	%xmm4, %xmm14
	movsd	%xmm14, 152(%rsp)

	movsd	144(%rsp), %xmm14
	mulsd	%xmm2, %xmm14
	movsd	%xmm14, 160(%rsp)

	movsd	144(%rsp), %xmm14
	mulsd	%xmm3, %xmm14
	movsd	%xmm14, 168(%rsp)

	movsd	128(%rsp), %xmm14
	addsd	%xmm4, %xmm14
	mulsd	%xmm1, %xmm14
	movsd	%xmm14, 176(%rsp)

	movapd	%xmm7, %xmm14
	mulsd	%xmm8, %xmm14
	movsd	%xmm14, 184(%rsp)

	movapd	%xmm8, %xmm14
	mulsd	%xmm14, %xmm14
	mulsd	%xmm7, %xmm14
	addsd	%xmm11, %xmm14
	movsd	%xmm14, 192(%rsp)

	movsd	184(%rsp), %xmm14
	mulsd	%xmm9, %xmm14
	movsd	%xmm14, 200(%rsp)

	movsd	184(%rsp), %xmm14
	mulsd	%xmm10, %xmm14
	movsd	%xmm14, 208(%rsp)

	movsd	136(%rsp), %xmm14
	addsd	%xmm11, %xmm14
	mulsd	%xmm8, %xmm14
	movsd	%xmm14, 216(%rsp)

	testq	%r15, %r15
	jz	.Lhllc

	movq	(%r11,%rcx,8), %rax
	testq	%rax, %rax
	jnz	.Lhlle
	movq	8(%r11,%rcx,8), %rax
	testq	%rax, %rax
	jz	.Lhllc

.Lhlle:
	movsd	112(%rsp), %xmm12
	movsd	$0.0, %xmm14
	ucomisd	%xmm14, %xmm12
	jbe	.Lhlle_mid
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	144(%rsp), (%rax)
	movsd	152(%rsp), 8(%rax)
	movsd	160(%rsp), 16(%rax)
	movsd	168(%rsp), 24(%rax)
	movsd	176(%rsp), 32(%rax)
	jmp	.Lnext

.Lhlle_mid:
	movsd	120(%rsp), %xmm13
	movsd	$0.0, %xmm14
	ucomisd	%xmm14, %xmm13
	jb	.Lhlle_right

	movsd	120(%rsp), %xmm14
	movsd	112(%rsp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	120(%rsp), %xmm0
	mulsd	%xmm15, %xmm0

	movsd	120(%rsp), %xmm1
	movsd	144(%rsp), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	112(%rsp), %xmm3
	movsd	184(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	subsd	%xmm4, %xmm2
	movsd	56(%rsp), %xmm5
	movsd	0(%rsp), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm0
	addsd	%xmm0, %xmm2
	divsd	%xmm14, %xmm2

	movsd	120(%rsp), %xmm1
	movsd	152(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	112(%rsp), %xmm5
	movsd	192(%rsp), %xmm6
	mulsd	%xmm5, %xmm6
	subsd	%xmm6, %xmm4
	movsd	184(%rsp), %xmm5
	movsd	144(%rsp), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm5, %xmm0
	addsd	%xmm0, %xmm4
	divsd	%xmm14, %xmm4

	movsd	120(%rsp), %xmm1
	movsd	160(%rsp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	112(%rsp), %xmm5
	movsd	200(%rsp), %xmm3
	mulsd	%xmm5, %xmm3
	subsd	%xmm3, %xmm6
	movsd	56(%rsp), %xmm3
	movsd	72(%rsp), %xmm5
	mulsd	%xmm5, %xmm3
	movsd	0(%rsp), %xmm4
	movsd	16(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm6
	divsd	%xmm14, %xmm6

	movsd	120(%rsp), %xmm1
	movsd	168(%rsp), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	112(%rsp), %xmm3
	movsd	208(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	subsd	%xmm4, %xmm5
	movsd	56(%rsp), %xmm4
	movsd	80(%rsp), %xmm3
	mulsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	movsd	24(%rsp), %xmm5
	mulsd	%xmm5, %xmm3
	subsd	%xmm3, %xmm4
	mulsd	%xmm4, %xmm0
	addsd	%xmm0, %xmm5
	divsd	%xmm14, %xmm5

	movsd	120(%rsp), %xmm1
	movsd	176(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	112(%rsp), %xmm4
	movsd	216(%rsp), %xmm6
	mulsd	%xmm4, %xmm6
	subsd	%xmm6, %xmm3
	movsd	136(%rsp), %xmm6
	movsd	128(%rsp), %xmm4
	subsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm0
	addsd	%xmm0, %xmm3
	divsd	%xmm14, %xmm3

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm2, (%rax)
	movsd	%xmm4, 8(%rax)
	movsd	%xmm6, 16(%rax)
	movsd	%xmm5, 24(%rax)
	movsd	%xmm3, 32(%rax)
	jmp	.Lnext

.Lhlle_right:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	184(%rsp), (%rax)
	movsd	192(%rsp), 8(%rax)
	movsd	200(%rsp), 16(%rax)
	movsd	208(%rsp), 24(%rax)
	movsd	216(%rsp), 32(%rax)
	jmp	.Lnext

.Lhllc:
	movsd	112(%rsp), %xmm12
	movsd	$0.0, %xmm14
	ucomisd	%xmm14, %xmm12
	jbe	.Lhllc_left
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	144(%rsp), (%rax)
	movsd	152(%rsp), 8(%rax)
	movsd	160(%rsp), 16(%rax)
	movsd	168(%rsp), 24(%rax)
	movsd	176(%rsp), 32(%rax)
	jmp	.Lnext

.Lhllc_left:
	movsd	120(%rsp), %xmm14
	movsd	64(%rsp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	112(%rsp), %xmm0
	movsd	8(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	56(%rsp), %xmm2
	movsd	64(%rsp), %xmm3
	mulsd	%xmm3, %xmm2
	mulsd	%xmm14, %xmm2
	movsd	0(%rsp), %xmm4
	movsd	8(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	subsd	%xmm4, %xmm2
	movsd	32(%rsp), %xmm4
	movsd	88(%rsp), %xmm5
	subsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm2
	movsd	56(%rsp), %xmm4
	mulsd	%xmm14, %xmm4
	movsd	0(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, 224(%rsp)

	movsd	8(%rsp), %xmm4
	movsd	%xmm2, %xmm5
	subsd	%xmm4, %xmm5
	movsd	0(%rsp), %xmm4
	mulsd	%xmm0, %xmm4
	mulsd	%xmm5, %xmm4
	movsd	32(%rsp), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, 232(%rsp)

	movsd	$0.0, %xmm5
	ucomisd	%xmm5, %xmm2
	jbe	.Lhllc_ls
	movsd	120(%rsp), %xmm5
	ucomisd	%xmm5, %xmm2
	jb	.Lhllc_rs
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	184(%rsp), (%rax)
	movsd	192(%rsp), 8(%rax)
	movsd	200(%rsp), 16(%rax)
	movsd	208(%rsp), 24(%rax)
	movsd	216(%rsp), 32(%rax)
	jmp	.Lnext

.Lhllc_ls:
	movsd	112(%rsp), %xmm14
	movsd	8(%rsp), %xmm15
	subsd	%xmm15, %xmm14
	movsd	112(%rsp), %xmm0
	movsd	224(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	%xmm0, %xmm14
	movsd	%xmm14, 240(%rsp)

	movsd	0(%rsp), %xmm0
	mulsd	%xmm14, %xmm0
	movsd	224(%rsp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	0(%rsp), %xmm1
	movsd	16(%rsp), %xmm2
	mulsd	%xmm2, %xmm1
	mulsd	%xmm14, %xmm1
	movsd	0(%rsp), %xmm2
	movsd	24(%rsp), %xmm3
	mulsd	%xmm3, %xmm2
	mulsd	%xmm14, %xmm2
	movsd	128(%rsp), %xmm3
	mulsd	%xmm14, %xmm3
	movsd	232(%rsp), %xmm4
	movsd	224(%rsp), %xmm5
	mulsd	%xmm5, %xmm4
	movsd	32(%rsp), %xmm5
	movsd	8(%rsp), %xmm6
	mulsd	%xmm6, %xmm5
	subsd	%xmm5, %xmm4
	movsd	112(%rsp), %xmm5
	movsd	224(%rsp), %xmm6
	subsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3

	movsd	144(%rsp), %xmm4
	movsd	0(%rsp), %xmm5
	movsd	%xmm0, %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm12, %xmm5
	addsd	%xmm4, %xmm5

	movsd	152(%rsp), %xmm4
	movsd	144(%rsp), %xmm5
	movsd	%xmm0, %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm12, %xmm5
	addsd	%xmm4, %xmm5

	movsd	160(%rsp), %xmm4
	movsd	0(%rsp), %xmm5
	movsd	16(%rsp), %xmm6
	mulsd	%xmm6, %xmm5
	movsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm12, %xmm5
	addsd	%xmm4, %xmm5

	movsd	168(%rsp), %xmm4
	movsd	0(%rsp), %xmm5
	movsd	24(%rsp), %xmm6
	mulsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm12, %xmm5
	addsd	%xmm4, %xmm5

	movsd	176(%rsp), %xmm4
	movsd	128(%rsp), %xmm5
	movsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm12, %xmm5
	addsd	%xmm4, %xmm5

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm5, (%rax)
	movsd	%xmm5, 8(%rax)
	movsd	%xmm5, 16(%rax)
	movsd	%xmm5, 24(%rax)
	movsd	%xmm5, 32(%rax)
	jmp	.Lnext

.Lhllc_rs:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	184(%rsp), (%rax)
	movsd	192(%rsp), 8(%rax)
	movsd	200(%rsp), 16(%rax)
	movsd	208(%rsp), 24(%rax)
	movsd	216(%rsp), 32(%rax)
	jmp	.Lnext

.Lzero:
	movsd	$0.0, %xmm0
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm0, (%rax)
	movsd	%xmm0, 8(%rax)
	movsd	%xmm0, 16(%rax)
	movsd	%xmm0, 24(%rax)
	movsd	%xmm0, 32(%rax)
	jmp	.Lnext

.Lnext:
	incl	%rcx
	jmp	.Lloop

.Lend:
	addq	$256, %rsp
	popl	%r10
	popl	%r11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbx
	popq	%rbp
	ret

.size	spark_riemann, .-spark_riemann
