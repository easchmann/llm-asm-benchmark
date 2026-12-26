	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
# void prefix_sum(long n /*rdi*/, const long *a /*rsi*/, long *out /*rdx*/)
#
# Note: the plan's cross-lane step (vperm2i128 imm 0x08) only copies whole
# 128-bit lanes, which would place x0 (not x0+x1) into element 2.  It is
# replaced here by vpermq (broadcast element 1 = x0+x1) plus vpblendd with
# a zero register to mask the low lane, yielding [0, 0, x0+x1, x0+x1].
prefix_sum:
	vpxor	%ymm3, %ymm3, %ymm3	# ymm3 = carry: running total in all 4 lanes
	vpxor	%ymm4, %ymm4, %ymm4	# ymm4 = constant zero (for lane masking)

	movq	%rdi, %rcx
	shrq	$2, %rcx		# rcx = number of full 4-element blocks
	testq	%rcx, %rcx
	je	.Ltail_setup

	.p2align 4
.Lblock_loop:
	vmovdqu	(%rsi), %ymm0		# ymm0 = [x0, x1, x2, x3]
	vpslldq	$8, %ymm0, %ymm1	# ymm1 = [0, x0, 0, x2]  (per-128-bit lane)
	vpaddq	%ymm1, %ymm0, %ymm0	# ymm0 = [x0, x0+x1, x2, x2+x3]
	vpermq	$0x55, %ymm0, %ymm1	# ymm1 = [x0+x1, x0+x1, x0+x1, x0+x1]
	vpblendd $0xF0, %ymm1, %ymm4, %ymm1 # ymm1 = [0, 0, x0+x1, x0+x1]
	vpaddq	%ymm1, %ymm0, %ymm0	# inclusive scan of this block:
					# [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
	vpaddq	%ymm3, %ymm0, %ymm0	# add carry of all previous blocks
	vmovdqu	%ymm0, (%rdx)		# store out[4k..4k+3]
	vpermq	$0xFF, %ymm0, %ymm3	# carry = broadcast element 3 (new total)
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lblock_loop

.Ltail_setup:
	vmovq	%xmm3, %r8		# r8 = total so far (0 if no block ran)
	movq	%rdi, %rcx
	andq	$3, %rcx		# rcx = n & 3 remaining elements
	testq	%rcx, %rcx
	je	.Ldone

.Ltail_loop:
	movq	(%rsi), %r9
	addq	%r9, %r8		# running total (wraps mod 2^64 like vpaddq)
	movq	%r8, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
