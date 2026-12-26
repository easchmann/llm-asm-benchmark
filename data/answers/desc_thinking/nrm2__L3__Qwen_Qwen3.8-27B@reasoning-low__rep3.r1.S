	.text
	.globl nrm2
	.type nrm2, @function
	.size nrm2, .-nrm2

nrm2:
	# Input:  rdi = n, rsi = x (double*)
	# Output: xmm0 = sqrt(sum(x[i]^2))
	#
	# Algorithm (scaled to avoid overflow/underflow):
	#   Pass 1: M = max |x[i]|
	#   Pass 2: s = sum ((x[i]/M)^2)
	#   Result: M * sqrt(s)

	# Save arguments
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x (saved for pass 2)

	testq	%r12, %r12
	jle	.Lzero

	# ========== PASS 1: Find M = max |x[i]| ==========
	movq	%rsi, %r14		# r14 = working pointer
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (max accumulator)

	# Create absolute value mask (clear sign bit)
	movabsq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm1
	vbroadcastsd %xmm1, %ymm1	# ymm1 = abs mask in all lanes

	movq	%r12, %rcx
	shrq	$2, %rcx
	cmpq	$0, %rcx
	je	.Lp1_scalar

.Lp1_loop:
	vmovupd	0(%r14), %ymm2
	vandpd	%ymm1, %ymm2, %ymm2	# |x|
	vmaxpd	%ymm0, %ymm2, %ymm0	# max
	addq	$32, %r14
	decq	%rcx
	jg	.Lp1_loop

	# Horizontal max of ymm0
	vextractf128 $1, %ymm0, %xmm2
	vmaxpd	%xmm0, %xmm2, %xmm0
	vshufpd	$0x1, %xmm0, %xmm0, %xmm2
	vmaxpd	%xmm0, %xmm2, %xmm0
	# xmm0 = [M, M, M, M]

	# Scalar remainder
	movq	%r12, %rcx
	andq	$3, %rcx
	cmpq	$0, %rcx
	je	.Lp1_done
.Lp1_scalar:
	movsd	0(%r14), %xmm2
	movabsq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm3
	andpd	%xmm3, %xmm2, %xmm2	# |x[i]|
	vmaxsd	%xmm0, %xmm2, %xmm0
	addq	$8, %r14
	decq	%rcx
	jne	.Lp1_scalar
.Lp1_done:

	# Check M == 0 or NaN
	vxorpd	%xmm1, %xmm1, %xmm1
	ucomisd	%xmm1, %xmm0		# compare 0 with M
	jp	.Lzero			# NaN
	jz	.Lzero			# M == 0

	# ========== PASS 2: s = sum((x[i]/M)^2) ==========
	# Compute inv_M = 1.0 / M
	movabsq	$0x3FF0000000000000, %rax
	movq	%rax, %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1	# xmm1 = 1/M

	# Broadcast 1/M to YMM
	vbroadcastsd %xmm1, %ymm1	# ymm1 = [1/M, 1/M, 1/M, 1/M]

	# Init sum and pointer
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = 0 (sum accumulator)
	movq	%r13, %r14		# r14 = x (reset)

	movq	%r12, %rcx
	shrq	$2, %rcx
	cmpq	$0, %rcx
	je	.Lp2_scalar

.Lp2_loop:
	vmovupd	0(%r14), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3	# y = x/M
	vmulpd	%ymm3, %ymm3, %ymm3	# y^2
	vaddpd	%ymm2, %ymm3, %ymm2	# sum += y^2
	addq	$32, %r14
	decq	%rcx
	jg	.Lp2_loop

	# Scalar remainder
	movq	%r12, %rcx
	andq	$3, %rcx
	cmpq	$0, %rcx
	je	.Lhsum
.Lp2_scalar:
	movsd	0(%r14), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# y = x * (1/M)
	vmulsd	%xmm3, %xmm3, %xmm3	# y^2
	vaddsd	%xmm2, %xmm3, %xmm2	# sum[0] += y^2
	addq	$8, %r14
	decq	%rcx
	jne	.Lp2_scalar

	# Horizontal sum of ymm2
.Lhsum:
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm2
	vshufpd	$0x1, %xmm2, %xmm2, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm2
	# xmm2 = [total, total]

	# Result = M * sqrt(total)
	vsqrtpd	%xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm0	# M * sqrt(s)

	vzeroupper
	ret

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
