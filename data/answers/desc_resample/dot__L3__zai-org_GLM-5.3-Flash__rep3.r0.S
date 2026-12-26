	.text
	.globl dot
	.type  dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	%rdi, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	je	.Lscalar

	movq	%rax, %r9
	shlq	$2, %r9

.Lloop4:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vfmadd231pd %ymm1, %ymm2, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jne	.Lloop4

	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm0, %xmm1, %xmm1
	vmovapd	%xmm1, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm0

	subq	%r9, %rdi
	shlq	$3, %r9
	addq	%r9, %rsi
	addq	%r9, %rdx

.Lscalar:
	testq	%rdi, %rdi
	je	.Ldone
.LloopS:
	vmovsd	(%rsi), %xmm1
	vfmadd231sd %xmm1, (%rdx), %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.LloopS

.Ldone:
	vzeroupper
	ret
	.size dot, .-dot
