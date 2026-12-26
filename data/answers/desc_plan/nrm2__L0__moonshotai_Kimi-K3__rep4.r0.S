# nrm2.S -- double nrm2(long n, const double *x)
#
# Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]).
# System V AMD64 ABI: rdi = n, rsi = x, result returned in xmm0.
# Leaf function: no calls, no stack use, only caller-saved registers touched.

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# Derive the three loop trip counts from n.
	# Identity: n = 16*(n>>4) + 4*((n>>2)&3) + (n&3)
	movq	%rdi, %rax
	shrq	$4, %rax		# rax = n >> 4        (16-elem block trips)
	movq	%rdi, %rcx
	shrq	$2, %rcx
	andq	$3, %rcx		# rcx = (n >> 2) & 3  (4-elem vector trips)
	movq	%rdi, %rdx
	andq	$3, %rdx		# rdx = n & 3         (scalar tail trips)

	# Four independent 256-bit accumulators to hide vaddpd latency.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# ---- Loop A: 16 doubles (128 bytes) per iteration, rax trips ----
	testq	%rax, %rax
	jz	.La_done
.La_loop:
	vmovupd	(%rsi),   %ymm4
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi
	decq	%rax
	jnz	.La_loop
.La_done:

	# ---- Loop B: 4 doubles (32 bytes) per iteration, rcx trips ----
	testq	%rcx, %rcx
	jz	.Lb_done
.Lb_loop:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lb_loop
.Lb_done:

	# ---- Horizontal reduction: 4 accumulators -> scalar in xmm0 low ----
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0	# 4 lane sums in ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 lane sums in xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total partial sum in xmm0 low

	# ---- Loop C: 1 double (8 bytes) per iteration, rdx trips ----
	testq	%rdx, %rdx
	jz	.Lc_done
.Lc_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%rdx
	jnz	.Lc_loop
.Lc_done:

	vsqrtsd	%xmm0, %xmm0, %xmm0	# return value in xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
