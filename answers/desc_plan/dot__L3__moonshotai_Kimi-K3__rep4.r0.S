	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   RDI = n (>= 1), RSI = x, RDX = y; result returned in XMM0.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# four independent accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rcx
	andq	$-16, %rcx		# RCX = n & -16  (bound for 16-wide loop)
	movq	%rdi, %r8
	andq	$-4, %r8		# R8  = n & -4   (bound for 4-wide loop)
	xorl	%eax, %eax		# RAX = i = 0

	jmp	.Lchk16

	.p2align 4
.Lloop16:				# 16 doubles per iteration
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
.Lchk16:
	cmpq	%rcx, %rax
	jl	.Lloop16

	jmp	.Lchk4

	.p2align 4
.Lloop4:				# 4 doubles per iteration (0..3 times)
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
.Lchk4:
	cmpq	%r8, %rax
	jl	.Lloop4

	# Fold the four YMM accumulators into two doubles in XMM0.
	# (Must precede the 128-bit/scalar tail ops below, which
	#  would zero the upper half of YMM0.)
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# two partial sums in XMM0

	# Tail: 0..3 remaining elements, selected by the low two bits of n.
	testb	$2, %dil
	je	.Lno2
	vmovupd	(%rsi,%rax,8), %xmm4	# 2 more elements
	vmulpd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	addq	$2, %rax
.Lno2:
	testb	$1, %dil
	je	.Lno1
	vmovsd	(%rsi,%rax,8), %xmm4	# 1 more element
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
.Lno1:
	# Final horizontal fold: low + high -> low double of XMM0.
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	vzeroupper
	ret

	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
