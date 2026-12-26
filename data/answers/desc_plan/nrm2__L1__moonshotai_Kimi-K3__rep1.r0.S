# double nrm2(long n, const double *x)
#
# Arguments (System V AMD64):
#   %rdi = n  (number of elements, n >= 1)
#   %rsi = x  (pointer to n doubles)
# Return:
#   %xmm0 = sqrt( sum_{i=0}^{n-1} x[i]*x[i] )
#
# Strategy:
#   Phase A: main AVX loop, 16 elements/iteration, four ymm accumulators.
#   Phase B: cleanup loop, 4 elements/iteration (0-3 trips).
#   Phase C: horizontal reduction of ymm0..ymm3 into one scalar in xmm0.
#   Phase D: scalar tail loop (0-3 trips) directly into xmm0.
#   Phase E: square root, vzeroupper, return.
#
# Leaf function: no calls, no stack frame, no callee-saved registers touched.

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# Zero all four accumulators unconditionally: the horizontal
	# reduction reads them even if the main loop runs zero times.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# -------- Phase A: 16 elements per iteration --------
	movq	%rdi, %rcx
	shrq	$4, %rcx		# count16 = n >> 4 (ZF set if zero)
	jz	.Lmain_done		# zero-trip guard

	.p2align	4
.Lmain:
	vmovupd	  0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	 32(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	 64(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	 96(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rsi		# stride = 16 * 8 bytes
	decq	%rcx
	jnz	.Lmain
.Lmain_done:

	# rem = n & 15 stays in %rdx until the scalar tail count is derived.
	movq	%rdi, %rdx
	andq	$15, %rdx		# rem = n & 15

	# -------- Phase B: 4 elements per iteration (0-3 trips) --------
	movq	%rdx, %rcx
	shrq	$2, %rcx		# count4 = rem >> 2
	jz	.Lvec_done

	.p2align	4
.Lvec4:
	vmovupd	0(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi		# stride = 4 * 8 bytes
	decq	%rcx
	jnz	.Lvec4
.Lvec_done:

	# -------- Phase C: horizontal reduction -> scalar in xmm0 --------
	vaddpd	%ymm1, %ymm0, %ymm0	# ymm0 += ymm1
	vaddpd	%ymm3, %ymm2, %ymm2	# ymm2 += ymm3
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 = total of all 16 lanes

	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# two doubles left in xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = high double of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# vector total in low double of xmm0

	# -------- Phase D: scalar tail (0-3 elements) --------
	andq	$3, %rdx		# count1 = rem & 3
	jz	.Ltail_done		# (rdx is dead afterwards: use it as counter)

	.p2align	4
.Ltail:
	vmovsd	0(%rsi), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi		# stride = 1 * 8 bytes
	decq	%rdx
	jnz	.Ltail
.Ltail_done:

	# -------- Phase E: finish --------
	vsqrtsd	%xmm0, %xmm0, %xmm0	# xmm0 = sqrt(total)
	vzeroupper				# 256-bit regs were dirtied
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
