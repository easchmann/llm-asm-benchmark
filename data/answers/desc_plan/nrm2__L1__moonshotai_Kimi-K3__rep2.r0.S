	.text
	.globl	nrm2
	.type	nrm2, @function
# double nrm2(long n, const double *x)
#   %rdi = n, %rsi = x, result returned in %xmm0
nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator A = 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator B = 0
	xorl	%eax, %eax		# i = 0
	movq	%rdi, %rcx
	andq	$-8, %rcx		# rcx = n & -8  (main loop bound)
	movq	%rdi, %rdx
	andq	$-4, %rdx		# rdx = n & -4  (4-wide bound)

	cmpq	%rcx, %rax
	jae	.Lmain_done
.Lmain_loop:				# 8 elements per iteration
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# A += x[i..i+3]^2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1	# B += x[i+4..i+7]^2
	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lmain_loop
.Lmain_done:
	vaddpd	%ymm1, %ymm0, %ymm0	# merge accumulator chains

	cmpq	%rdx, %rax		# optional single 4-wide group
	jae	.Lquad_done
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
.Lquad_done:

	# horizontal reduction: ymm0 -> low double of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# two pairwise sums
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total in xmm0 low lane

	cmpq	%rdi, %rax		# scalar tail: 0..3 elements
	jae	.Ltail_done
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop
.Ltail_done:

	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt(s)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
