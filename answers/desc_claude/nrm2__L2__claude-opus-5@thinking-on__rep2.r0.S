	.text
	.globl	nrm2
	.type	nrm2, @function
# double nrm2(long n /* rdi */, const double *x /* rsi */)
#   returns sqrt( sum_{i<n} x[i]*x[i] )  in xmm0
nrm2:
	vxorpd	%xmm0, %xmm0, %xmm0		# four 256-bit accumulators
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorl	%ecx, %ecx			# i = 0

	leaq	-15(%rdi), %rdx			# limit for 16-wide body
	cmpq	%rdx, %rcx
	jge	.Lpost16
.L16:
	vmovupd	  (%rsi,%rcx,8), %ymm4
	vmovupd	32(%rsi,%rcx,8), %ymm5
	vmovupd	64(%rsi,%rcx,8), %ymm6
	vmovupd	96(%rsi,%rcx,8), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rcx
	cmpq	%rdx, %rcx
	jl	.L16
.Lpost16:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	leaq	-3(%rdi), %rdx			# limit for 4-wide body
	cmpq	%rdx, %rcx
	jge	.Lpost4
.L4:
	vmovupd	(%rsi,%rcx,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rdx, %rcx
	jl	.L4
.Lpost4:
	vextractf128 $1, %ymm0, %xmm1		# horizontal reduction
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdi, %rcx
	jge	.Ldone
.Lscalar:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
