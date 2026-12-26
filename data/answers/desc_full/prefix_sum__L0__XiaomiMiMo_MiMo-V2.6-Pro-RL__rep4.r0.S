/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = out
 *
 * AVX2 implementation.  n >= 1 is guaranteed, a and out do not overlap.
 *
 * Idea: for four consecutive elements x0..x3 we need
 *     [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3] + c
 * (c = running sum before the block).  With
 *     p = x + (x shifted left one qword inside each 128-bit lane)
 *       = [x0, x0+x1, x2, x2+x3]        (L = p[1] = x0+x1)
 * the desired result is simply
 *     p + [c, c, L, L]        (blend picks L for the upper two qwords)
 * The next carry is out[3], broadcast to all four lanes, so a single
 * `vpermq` re-seeds the carry register.
 *
 * The main loop handles eight elements at a time: inside the loop the
 * carry flows from the first 4-lane block to the second, which keeps the
 * loop-carried dependency chain short (it is re-seeded only once per 8
 * elements).  The remaining 0..7 elements fall through to a 4-element
 * vector loop and finally to a scalar loop.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	vpxor	%ymm1, %ymm1, %ymm1		# ymm1 = [c,c,c,c], c = 0

	cmp	$8, %rdi
	jb	.Ltail8

	.p2align 4
.Lloop8:
	vmovdqu	(%rsi), %ymm4			# A = a[i .. i+3]
	vmovdqu	32(%rsi), %ymm5			# B = a[i+4 .. i+7]

	# p = x + (x << 8 bytes inside each 128-bit half) = [x0, x0+x1, x2, x2+x3]
	vpslldq	$8, %ymm4, %ymm2
	vpaddq	%ymm2, %ymm4, %ymm2		# pA
	vpslldq	$8, %ymm5, %ymm3
	vpaddq	%ymm3, %ymm5, %ymm3		# pB

	# out = p + [c, c, L, L], L = p[1] = x0+x1
	vpermq	$0x55, %ymm2, %ymm0		# broadcast L_A
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, L_A, L_A]
	vpaddq	%ymm0, %ymm2, %ymm2		# outA
	vmovdqu	%ymm2, (%rdx)
	vpermq	$0xff, %ymm2, %ymm1		# c = outA[3] = c + sum(A)

	vpermq	$0x55, %ymm3, %ymm0		# broadcast L_B
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, L_B, L_B]
	vpaddq	%ymm0, %ymm3, %ymm3		# outB
	vmovdqu	%ymm3, 32(%rdx)
	vpermq	$0xff, %ymm3, %ymm1		# c = outB[3] = c + sum(A) + sum(B)

	add	$64, %rsi
	add	$64, %rdx
	sub	$8, %rdi
	cmp	$8, %rdi
	jae	.Lloop8

.Ltail8:					# 0 <= rdi < 8
	cmp	$4, %rdi
	jb	.Lscalar

.Lloop4:					# exactly one 4-element block left
	vmovdqu	(%rsi), %ymm2			# x
	vpslldq	$8, %ymm2, %ymm0
	vpaddq	%ymm0, %ymm2, %ymm2		# p = [x0, x0+x1, x2, x2+x3]
	vpermq	$0x55, %ymm2, %ymm0		# L = x0+x1
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, L, L]
	vpaddq	%ymm0, %ymm2, %ymm2		# out vector
	vmovdqu	%ymm2, (%rdx)
	vpermq	$0xff, %ymm2, %ymm1		# c = out[3]
	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.Lloop4

.Lscalar:					# 0 <= rdi <= 3
	test	%rdi, %rdi
	jz	.Ldone
	movq	%xmm1, %rax			# rax = c (lane 0 of the carry broadcast)
.Lsloop:
	add	(%rsi), %rax
	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
