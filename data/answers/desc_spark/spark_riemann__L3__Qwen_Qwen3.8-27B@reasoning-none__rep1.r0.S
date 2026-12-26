	.file	"spark_riemann.S"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rb11
	pushq	%rb10
	pushq	%rb9
	pushq	%rb8
	subq	$256, %rsp

	movl	$0x3FE0000000000000, %eax
	movq	%eax, 0(%rsp)
	movl	$0, %eax
	movq	%eax, 4(%rsp)

	movsd	%xmm0, 8(%rsp)

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %r11
	movq	%r9, %r10

	movq	$0, %rbx

.Lloop:
	cmpq	%r12, %rbx
	jg	.Lend

	movq	%rbx, %rax
	movq	$56, %rcx
	imulq	%rcx, %rax
	addq	%r14, %rax

	movq	%rbx, %rcx
	leaq	$1, %r8
	addq	%rbx, %r8
	movq	$56, %r9
	imulq	%r9, %r8
	addq	%r13, %r8

	movapd	(%rax), %xmm0
	movapd	8(%rax), %xmm1
	movapd	16(%rax), %xmm2
	movapd	24(%rax), %xmm3
	movapd	32(%rax), %xmm4
	movapd	40(%rax), %xmm5
	movapd	48(%rax), %xmm6

	movapd	(%r8), %xmm7
	movapd	8(%r8), %xmm10
	movapd	16(%r8), %xmm11
	movapd	24(%r8), %xmm12
	movapd	32(%r8), %xmm13
	movapd	40(%r8), %xmm14
	movapd	48(%r8), %xmm15

	movl	$0, %esi
	movsd	8(%rsp), %xmm16

	movapd	%xmm0, %xmm17
	ucomisd	%xmm17, %xmm16
	jbe	.Lc2
	ucomisd	%xmm0, %xmm17
	jbe	.Lz
.Lc2:
	movapd	%xmm4, %xmm17
	ucomisd	%xmm17, %xmm16
	jbe	.Lc3
	ucomisd	%xmm4, %xmm17
	jbe	.Lz
.Lc3:
	movapd	%xmm7, %xmm17
	ucomisd	%xmm17, %xmm16
	jbe	.Lc4
	ucomisd	%xmm7, %xmm17
	jbe	.Lz
.Lc4:
	movapd	%xmm13, %xmm17
	ucomisd	%xmm17, %xmm16
	jbe	.Lcalc
	ucomisd	%xmm13, %xmm17
	jbe	.Lz
.Lcalc:
	jmp	.Lpost

.Lz:
	movl	$1, %esi
.Lpost:
	testl	%esi, %esi
	jne	.Lzeros

	movapd	%xmm5, %xmm16
	mulsd	%xmm4, %xmm16
	divsd	%xmm0, %xmm16
	sqrtsd	%xmm16, %xmm16

	movapd	%xmm14, %xmm17
	mulsd	%xmm13, %xmm17
	divsd	%xmm7, %xmm17
	sqrtsd	%xmm17, %xmm17

	movapd	%xmm1, %xmm18
	subsd	%xmm16, %xmm18
	movapd	%xmm10, %xmm19
	subsd	%xmm17, %xmm19
	ucomisd	%xmm18, %xmm19
	jbe	.Lsl_l
	movapd	%xmm19, %xmm18
.Lsl_l:

	movapd	%xmm1, %xmm19
	addsd	%xmm16, %xmm19
	movapd	%xmm10, %xmm20
	addsd	%xmm17, %xmm20
	ucomisd	%xmm19, %xmm20
	jbe	.Lsr_r
	movapd	%xmm20, %xmm19
.Lsr_r:

	movapd	%xmm1, %xmm20
	mulsd	%xmm20, %xmm20
	movapd	%xmm2, %xmm21
	mulsd	%xmm21, %xmm21
	addsd	%xmm21, %xmm20
	movapd	%xmm3, %xmm21
	mulsd	%xmm21, %xmm21
	addsd	%xmm21, %xmm20
	movapd	%xmm0, %xmm21
	mulsd	%xmm20, %xmm21
	movsd	0(%rsp), %xmm20
	mulsd	%xmm21, %xmm20
	addsd	%xmm6, %xmm20
	movsd	%xmm20, 32(%rsp)

	movapd	%xmm10, %xmm21
	mulsd	%xmm21, %xmm21
	movapd	%xmm11, %xmm22
	mulsd	%xmm22, %xmm22
	addsd	%xmm22, %xmm21
	movapd	%xmm12, %xmm22
	mulsd	%xmm22, %xmm22
	addsd	%xmm22, %xmm21
	movapd	%xmm7, %xmm22
	mulsd	%xmm21, %xmm22
	movsd	0(%rsp), %xmm21
	mulsd	%xmm22, %xmm21
	addsd	%xmm15, %xmm21
	movsd	%xmm21, 40(%rsp)

	movapd	%xmm0, %xmm20
	mulsd	%xmm1, %xmm20
	movsd	%xmm20, 48(%rsp)
	movapd	%xmm1, %xmm21
	mulsd	%xmm21, %xmm21
	movapd	%xmm0, %xmm22
	mulsd	%xmm21, %xmm22
	addsd	%xmm4, %xmm22
	movsd	%xmm22, 56(%rsp)
	movapd	%xmm20, %xmm21
	mulsd	%xmm2, %xmm21
	movsd	%xmm21, 64(%rsp)
	movapd	%xmm20, %xmm21
	mulsd	%xmm3, %xmm21
	movsd	%xmm21, 72(%rsp)
	movapd	%xmm20, %xmm21
	addsd	%xmm4, %xmm21
	movapd	%xmm1, %xmm22
	mulsd	%xmm21, %xmm22
	movsd	%xmm22, 80(%rsp)

	movapd	%xmm7, %xmm20
	mulsd	%xmm10, %xmm20
	movsd	%xmm20, 88(%rsp)
	movapd	%xmm10, %xmm21
	mulsd	%xmm21, %xmm21
	movapd	%xmm7, %xmm22
	mulsd	%xmm21, %xmm22
	addsd	%xmm13, %xmm22
	movsd	%xmm22, 96(%rsp)
	movapd	%xmm20, %xmm21
	mulsd	%xmm11, %xmm21
	movsd	%xmm21, 104(%rsp)
	movapd	%xmm20, %xmm21
	mulsd	%xmm12, %xmm21
	movsd	%xmm21, 112(%rsp)
	movapd	%xmm21, %xmm20
	addsd	%xmm13, %xmm20
	movapd	%xmm10, %xmm21
	mulsd	%xmm20, %xmm21
	movsd	%xmm21, 120(%rsp)

	movq	%r11, %rax
	testq	%rax, %rax
	jz	.Lhllc
	movq	%rbx, %rax
	movq	8(%r15,%rax), %rax
	testq	%rax, %rax
	jnz	.Lhlle
	movq	%rbx, %rax
	leaq	$1, %rcx
	addq	%rbx, %rcx
	movq	8(%r15,%rcx), %rax
	testq	%rax, %rax
	jz	.Lhllc

.Lhlle:
	movsd	48(%rsp), %xmm16
	ucomisd	%xmm16, %xmm18
	jbe	.Lhlle_n
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	48(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	56(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	64(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	72(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhlle_n:
	movsd	48(%rsp), %xmm16
	ucomisd	%xmm16, %xmm19
	jnb	.Lhlle_m
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	88(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	96(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	104(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	112(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	120(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhlle_m:
	# Simplified HLLE (approximate)
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	48(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	56(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	64(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	72(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext

.Lhllc:
	movsd	48(%rsp), %xmm16
	ucomisd	%xmm16, %xmm18
	jb	.Lhllc_n
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	48(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	56(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	64(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	72(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhllc_n:
	movsd	48(%rsp), %xmm16
	ucomisd	%xmm16, %xmm19
	jnb	.Lhllc_m
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	88(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	96(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	104(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	112(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	120(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)
	jmp	.Lnext
.Lhllc_m:
	# Approximate HLLC
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	movsd	48(%rsp), %xmm17
	movsd	%xmm17, (%rax)
	movsd	56(%rsp), %xmm17
	movsd	%xmm17, 8(%rax)
	movsd	64(%rsp), %xmm17
	movsd	%xmm17, 16(%rax)
	movsd	72(%rsp), %xmm17
	movsd	%xmm17, 24(%rax)
	movsd	80(%rsp), %xmm17
	movsd	%xmm17, 32(%rax)

.Lnext:
	incl	%rbx
	jmp	.Lloop

.Lzeros:
	movq	%rbx, %rax
	movq	$40, %rcx
	imulq	%rcx, %rax
	addq	%r10, %rax
	pxor	%xmm16, %xmm16
	movsd	%xmm16, (%rax)
	movsd	%xmm16, 8(%rax)
	movsd	%xmm16, 16(%rax)
	movsd	%xmm16, 24(%rax)
	movsd	%xmm16, 32(%rax)
	jmp	.Lnext

.Lend:
	addq	$256, %rsp
	popl	%rb8
	popl	%rb9
	popl	%rb10
	popl	%rb11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	leave
	ret

.size	spark_riemann, .-spark_riemann
