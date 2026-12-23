	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   n in %rdi, x in %rsi, y in %rdx; result returned in %xmm0.
# Leaf function: no stack frame, no callee-saved registers touched.
	.align	16
dot:
	# End pointer and loop limits (pointers advance through x and y).
	leaq	(%rsi,%rdi,8), %r8	# r8  = x + n          (one past the end)
	leaq	-128(%r8), %r9		# r9  = end - 16 doubles (main-loop limit)
	leaq	-32(%r8), %r10		# r10 = end - 4 doubles  (4-wide-loop limit)

	# Four independent accumulators.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# ---- Phase A: 16 doubles (128 bytes) per iteration ----
	jmp	.Lmain_test
	.align	16
.Lmain_loop:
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
.Lmain_test:
	cmpq	%r9, %rsi		# continue while rsi <= end-128
	jbe	.Lmain_loop		# (unsigned: a full 128 bytes must remain)

	# ---- Phase B: 4 doubles (32 bytes) per iteration ----
	jmp	.Lvec4_test
.Lvec4_loop:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	$32, %rsi
	addq	$32, %rdx
.Lvec4_test:
	cmpq	%r10, %rsi		# continue while rsi <= end-32
	jbe	.Lvec4_loop

	# ---- Phase C: horizontal reduction of ymm0..ymm3 into xmm0 ----
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# 4 lanes x 4 accumulators folded to 4 lanes

	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# high 128 bits added to low 128 bits
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# exact partial sum in low 64 bits of xmm0

	# ---- Phase D: scalar tail, 1 double (8 bytes) per iteration ----
	jmp	.Lscalar_test
.Lscalar_loop:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
.Lscalar_test:
	cmpq	%r8, %rsi		# continue while rsi < end
	jb	.Lscalar_loop

	vzeroupper			# avoid SSE/AVX transition penalty in caller
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
