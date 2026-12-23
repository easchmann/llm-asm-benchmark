	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   %rdi = n (n >= 1)
#   %rsi = x
#   result returned in %xmm0

nrm2:
	movq	%rdi, %rdx		# %rdx = remaining element count

	vxorpd	%ymm0, %ymm0, %ymm0	# four 4-lane accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

# ---- main loop: 16 elements (128 bytes) per iteration ----
	jmp	.Lmain_check
.Lmain_loop:
	vmovupd	0(%rsi), %ymm4
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4	# square each lane
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi
	subq	$16, %rdx
.Lmain_check:
	cmpq	$16, %rdx
	jge	.Lmain_loop

# ---- vector tail: 4 elements (32 bytes) per iteration ----
	jmp	.Lvec_check
.Lvec_loop:
	vmovupd	0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	subq	$4, %rdx
.Lvec_check:
	cmpq	$4, %rdx
	jge	.Lvec_loop

# ---- horizontal reduction of the 16 lane sums into %xmm0 ----
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0	# 4 lane sums in %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums in %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# full vector sum in %xmm0

# ---- scalar tail: 1 element (8 bytes) per iteration ----
	jmp	.Lscalar_check
.Lscalar_loop:
	vmovsd	0(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	subq	$1, %rdx
.Lscalar_check:
	testq	%rdx, %rdx
	jg	.Lscalar_loop

# ---- finish: sqrt of total sum, result already in %xmm0 ----
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
