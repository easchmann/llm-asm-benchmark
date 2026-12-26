	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi=n, rsi=x, rdx=y, xmm0=a
	movq	%rdi, %r11
	movq	%rdi, %rax
	andq	$-4, %rax
	movq	%rax, %r10

	vbroadcastsd	%xmm0, %ymm0

vector_loop:
	cmpq	$0, %rax
	jle	.Lscalar_start

	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rax
	jmp	vector_loop

.Lscalar_start:
	# remaining = r11 - r10
	subq	%r10, %r11  # r11 = n mod 4

	# Scalar loop
	cmpq	$0, %r11
	jle	.Ldone

.Lscalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r11
	cmpq	$0, %r11
	jg	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size axpy, .-axpy
