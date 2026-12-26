	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n (>= 1), rsi = x
#   returns sqrt(sum_i x[i]^2) in xmm0
# Leaf function: uses only caller-saved registers, no stack frame.

nrm2:
	# --- derive the three loop trip counts from n ---
	movq	%rdi, %rcx
	shrq	$4, %rcx		# rcx = n >> 4        (16-element blocks)
	movq	%rdi, %rdx
	shrq	$2, %rdx
	andq	$3, %rdx		# rdx = (n >> 2) & 3  (4-element blocks)
	movq	%rdi, %r9
	andq	$3, %r9			# r9  = n & 3         (scalar tail)
	# invariant: 16*rcx + 4*rdx + r9 == n exactly

	# --- four independent sum-of-squares accumulators ---
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# --- Loop A: 16 doubles (128 bytes) per iteration ---
	testq	%rcx, %rcx
	jz	.LchkB
	.p2align 5
.LloopA:
	vmovupd	0(%rsi), %ymm4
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
	decq	%rcx
	jnz	.LloopA

	# --- Loop B: 4 doubles (32 bytes) per iteration, 0..3 times ---
.LchkB:
	testq	%rdx, %rdx
	jz	.Lreduce
.LloopB:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	decq	%rdx
	jnz	.LloopB

	# --- reduce ymm0..ymm3 to a scalar in xmm0 ---
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# 4 partial sums in ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums in xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# total in low qword of xmm0

	# --- Loop C: scalar tail, 0..3 elements ---
	testq	%r9, %r9
	jz	.Lfinish
.LloopC:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%r9
	jnz	.LloopC

	# --- sqrt and return ---
.Lfinish:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
