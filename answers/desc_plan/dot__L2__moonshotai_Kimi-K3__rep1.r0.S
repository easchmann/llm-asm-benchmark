	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns xmm0 = sum_i x[i] * y[i]
#
# Uses AVX (256-bit), 4 accumulators, 16 elements per main-loop iteration,
# a 4-wide loop, then a scalar tail. No callee-saved registers touched.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1		# accumulator 1
	vxorpd	%ymm2, %ymm2, %ymm2		# accumulator 2
	vxorpd	%ymm3, %ymm3, %ymm3		# accumulator 3
	xorl	%eax, %eax			# i = 0
	movq	%rdi, %rcx
	andq	$-16, %rcx			# rcx = n rounded down to multiple of 16
	movq	%rdi, %r8
	andq	$-4, %r8			# r8  = n rounded down to multiple of 4

	# ---- main loop: 16 elements (4 ymm vectors) per iteration ----
.Lloop16:
	cmpq	%rcx, %rax
	jge	.Lloop4

	vmovupd	0(%rsi,%rax,8), %ymm4
	vmovupd	0(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm4
	vmovupd	32(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm4
	vmovupd	64(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm4
	vmovupd	96(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
	jmp	.Lloop16

	# ---- 4-wide loop: one ymm vector (4 doubles) per iteration ----
.Lloop4:
	cmpq	%r8, %rax
	jge	.Lreduce

	vmovupd	0(%rsi,%rax,8), %ymm4
	vmovupd	0(%rdx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lloop4

	# ---- horizontal reduction of ymm0..ymm3 into scalar xmm0 ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		# ymm0 += ymm1
	vaddpd	%ymm3, %ymm2, %ymm2		# ymm2 += ymm3
	vaddpd	%ymm2, %ymm0, %ymm0		# ymm0 += ymm2
	vextractf128 $1, %ymm0, %xmm1		# xmm1 = high 128 bits of ymm0
	vaddpd	%xmm1, %xmm0, %xmm0		# two partial sums in xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1[lo] = xmm0[hi]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0[lo] = total so far

	# ---- scalar tail: remaining n & 3 elements ----
.Ltail:
	cmpq	%rdi, %rax
	jge	.Ldone

	vmovsd	0(%rsi,%rax,8), %xmm4
	vmulsd	0(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$1, %rax
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
