	.globl mvt
	.text

mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	movq	%rdi, %r12
	xorq	%r11, %r11

.Louter:
	vbroadcastsd (%r8, %r11, 8), %ymm4

	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%xmm6, %xmm6, %xmm6

	movq	%r9, %r10
	movq	%rcx, %rax
	movq	%rdx, %rcx
	movq	%r12, %rdx

.Linner:
	cmpq	$8, %rdx
	jb	.Ltail

	vmovupd	(%r10), %ymm0
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmulpd	%ymm4, %ymm0, %ymm3
	vmovupd	(%rcx), %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)

	addq	$64, %r10
	addq	$64, %rax
	addq	$64, %rcx
	subq	$8, %rdx
	jmp	.Linner

.Ltail:
	testq	%rdx, %rdx
	jz	.Lreduce

.Ltail_loop:
	movsd	(%r10), %xmm0
	movsd	(%rax), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm6

	movsd	(%r10), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	(%rcx), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%rcx)

	addq	$8, %r10
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Ltail_loop

.Lreduce:
	vextracti128 $1, %ymm2, %xmm1
	addsd	%xmm1, %xmm2
	movhlps	%xmm2, %xmm1
	addsd	%xmm1, %xmm2
	addsd	%xmm6, %xmm2
	movsd	(%rsi, %r11, 8), %xmm1
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%rsi, %r11, 8)

	incq	%r11
	leaq	(%r9, %r12, 8), %r9
	cmpq	%r12, %r11
	jl	.Louter

	ret
