	.text
	.globl	dot
	.type	dot, @function
# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns sum of x[i]*y[i] in xmm0
dot:
	movq	%rdi, %rcx		# rcx = remaining element count

	vxorpd	%ymm0, %ymm0, %ymm0	# four independent accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# ---- Stage A: main loop, 16 doubles (4 vectors) per iteration ----
	cmpq	$16, %rcx
	jb	.Lcheck4
.Lloop16:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm4
	vmulpd	32(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm4
	vmulpd	64(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm4
	vmulpd	96(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16, %rcx
	cmpq	$16, %rcx
	jae	.Lloop16

.Lcheck4:
	# ---- Stage B: 4 doubles (1 vector) per iteration ----
	cmpq	$4, %rcx
	jb	.Lreduce
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lloop4

.Lreduce:
	# ---- Stage D: horizontal reduction, ymm0..ymm3 -> xmm0 low lane ----
	vaddpd	%ymm1, %ymm0, %ymm0	# tree combine
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# low lane: L0+L2, high lane: L1+L3

	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = high lane of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low = total of vector work

	# ---- Stage C: scalar tail, 0..3 iterations ----
	testq	%rcx, %rcx
	je	.Ldone
.Lloop1:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rcx
	jne	.Lloop1

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
