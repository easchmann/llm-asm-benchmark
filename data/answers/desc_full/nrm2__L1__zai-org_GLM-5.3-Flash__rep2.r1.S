# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# Uses AVX: 4 doubles per vector iteration, scalar remainder.
# AT&T syntax, System V AMD64 ABI.

	.text
	.globl nrm2
nrm2:
	# rdi = n, rsi = x
	vpxor	%xmm4, %xmm4, %xmm4	# xmm4 = scalar accumulator (0.0)
	xorl	%eax, %eax		# rax = element index, always defined
	movq	%rdi, %r8
	shrq	$2, %r8			# r8 = number of full 4-element blocks
	movq	%r8, %rdx
	shlq	$2, %rdx
	subq	%rdx, %rdi		# rdi = tail count (n % 4)
	testq	%r8, %r8
	je	.Ltail

	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = vector accumulator (0.0)
.Lvec_loop:
	vmovupd	(%rsi,%rax,8), %ymm1	# load 4 doubles
	vmulpd	%ymm1, %ymm1, %ymm1	# squares
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rax
	decq	%r8
	jne	.Lvec_loop

	# horizontal reduction of ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# add high 128-bit lane
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# add the two low lanes
	vaddsd	%xmm0, %xmm4, %xmm4	# fold into scalar accumulator

.Ltail:
	testq	%rdi, %rdi
	je	.Ldone
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulpd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4
	incq	%rax
	decq	%rdi
	jne	.Ltail_loop

.Ldone:
	vsqrtsd	%xmm4, %xmm4, %xmm0	# result = sqrt(s)
	ret
