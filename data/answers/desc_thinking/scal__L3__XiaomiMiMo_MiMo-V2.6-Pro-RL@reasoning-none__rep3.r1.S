	.text
	.globl scal
	.p2align 4
scal:
	# void scal(long n, double a, double *x)
	# rdi = n, xmm0 = a, rdx = x

	# usings AVX ymm: vzeroupper at end.

	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm0

	movq	%rdx, %rsi
	movq	%rdi, %rcx

	# align x to 32 bytes if short run & misaligned
	cmpq	$4, %rcx
	jb	.Lscalar

	testl	$8, %esi
	jz	.Laligned

	# one scalar prologue element to reach 32-byte alignment
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	subq	$1, %rcx
	cmpq	$4, %rcx
	jb	.Lscalar

.Laligned:
	# rcx >= 4 here
	# at least 1 vector iteration: guaranteed 32-byte aligned
.Lvecloop:
	vmulpd	(%rsi), %ymm0, %ymm1
	vmovapd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvecloop

	# remainder rcx & 3
	testq	%rcx, %rcx
	jz	.Ldone

.Lscalar:
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	subq	$1, %rcx
	jnz	.Lscalar

.Ldone:
	vzeroupper
	ret
