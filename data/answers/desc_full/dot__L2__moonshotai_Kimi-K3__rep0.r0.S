	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns sum in xmm0

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# 4 independent accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rcx
	shrq	$4, %rcx		# count of 16-element blocks
	je	.Lcheck4
	.p2align 4
.Lloop16:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rsi), %ymm5
	vmulpd	32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rsi), %ymm4
	vmulpd	64(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	96(%rsi), %ymm5
	vmulpd	96(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rcx
	jne	.Lloop16
	vaddpd	%ymm1, %ymm0, %ymm0	# fold accumulators together
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

.Lcheck4:
	andq	$15, %rdi		# elements remaining (0..15)
	movq	%rdi, %rcx
	shrq	$2, %rcx		# count of 4-element blocks
	je	.Lreduce
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lloop4

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# horizontal sum ymm0 -> xmm0
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	andq	$3, %rdi		# scalar tail count (0..3)
	je	.Lret
.Ltail:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail

.Lret:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
