# axpy: y = a*x + y
# void axpy(long n, double a, const double *x, double *y)
#
# System V AMD64:
#   rdi = n, xmm0 = a, rsi = x, rdx = y
#
# Uses AVX (256-bit, 4 doubles/iter) + 128-bit and scalar tails.
# No FMA, no AVX-512, no calls, no stack frame (leaf function,
# only caller-saved registers used).

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# Broadcast a into both lanes of xmm0 and all 4 lanes of ymm0.
	# (Incoming xmm0's upper 64 bits may contain garbage, so they
	#  must be overwritten, not merely ignored: the 128-bit tail
	#  multiplies both lanes.  The low lane stays = a, so the
	#  scalar tail still works with xmm0.)
	vmovddup	%xmm0, %xmm0		# xmm0 = {a, a}
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	# ymm0 = {a, a, a, a}

	# rcx = n rounded down to a multiple of 4 (main-loop limit)
	movq	%rdi, %rcx
	andq	$-4, %rcx

	xorl	%eax, %eax		# i = 0
	testq	%rcx, %rcx
	jz	.Lpair			# n < 4: skip main loop

	# Main loop: 4 doubles per iteration
	.p2align	4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm1	# x[i..i+3]
	vmovupd	(%rdx,%rax,8), %ymm2	# y[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# a * x
	vaddpd	%ymm2, %ymm1, %ymm1	# a*x + y
	vmovupd	%ymm1, (%rdx,%rax,8)	# store back to y
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

.Lpair:
	# 2-element tail, iff bit 1 of n is set (runs at most once)
	testl	$2, %edi
	jz	.Lsingle
	vmovupd	(%rsi,%rax,8), %xmm1
	vmovupd	(%rdx,%rax,8), %xmm2
	vmulpd	%xmm0, %xmm1, %xmm1
	vaddpd	%xmm2, %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx,%rax,8)
	addq	$2, %rax

.Lsingle:
	# 1-element tail, iff bit 0 of n is set (runs at most once)
	testl	$1, %edi
	jz	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)

.Ldone:
	vzeroupper			# clear upper ymm state for caller
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
