	.text
	.globl scal
	.p2align 4
scal:
	# void scal(long n, double a, double *x)
	# rdi = n, xmm0 = a, rdx = x

	testq	%rdi, %rdi
	jle	.Ldone				# just in case n <= 0 (n>=1 required)

	movq	%rdi, %rcx
	movq	%rdx, %rsi

	# Broadcast a into all 4 lanes of ymm0
	vbroadcastsd	%xmm0, %ymm0

	cmpq	$4, %rcx
	jb	.Lscalar

	# Align x to 32 bytes
	testl	$8, %esi			# is the 8-byte (double) offset non-zero?
	jz	.Laligned

	# scalar prologue: process one element to reach 32-byte alignment
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	subq	$1, %rcx
	cmpq	$4, %rcx
	jb	.Lscalar

.Laligned:
	movq	%rcx, %rax
	shrq	$2, %rax			# number of full 4-wide chunks
	jz	.Lscalar

.Lvecloop:
	vmulpd	(%rsi), %ymm0, %ymm1
	vmovapd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$1, %rax
	jnz	.Lvecloop

	# Handle remainder: rcx & 3
	andq	$3, %rcx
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
