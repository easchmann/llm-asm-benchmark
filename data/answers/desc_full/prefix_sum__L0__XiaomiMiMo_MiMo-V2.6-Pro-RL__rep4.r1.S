/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = out
 * n >= 1, a and out do not overlap.
 *
 * AVX2 implementation.
 *
 * For four consecutive elements x0..x3 with running carry c the wanted
 * output is
 *     [c+x0, c+x0+x1, c+x0+x1+x2, c+x0+x1+x2+x3]
 *
 * With
 *     p = x + (x shifted left one qword inside each 128-bit lane)
 *       = [x0, x0+x1, x2, x2+x3]                (L = p[1] = x0+x1)
 * this equals
 *     p + [c, c, c+L, c+L]
 * Note that the upper two lanes need c+L (NOT just L); the previous
 * version forgot the carry there, which broke everything after the very
 * first 4-element block.  The new carry is out[3] = c + x0+x1+x2+x3,
 * broadcast to all lanes, so `vpermq $0xff` re-seeds the carry register.
 *
 * The main loop processes eight elements per iteration (two 4-element
 * blocks), re-seeding the carry only once per 8 elements.  The remaining
 * 0..7 elements fall through to a 4-element vector block and then to a
 * scalar loop.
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
	vmovdqu	(%rsi), %ymm4			# xA = a[i .. i+3]
	vmovdqu	32(%rsi), %ymm5			# xB = a[i+4 .. i+7]

	# p = [x0, x0+x1, x2, x2+x3]  (per 128-bit lane)
	vpslldq	$8, %ymm4, %ymm2
	vpaddq	%ymm2, %ymm4, %ymm2		# pA
	vpslldq	$8, %ymm5, %ymm3
	vpaddq	%ymm3, %ymm5, %ymm3		# pB

	# out = p + [c, c, c+L, c+L], L = p[1] = x0+x1
	vpermq	$0x55, %ymm2, %ymm0		# [L_A,L_A,L_A,L_A]
	vpaddq	%ymm1, %ymm0, %ymm0		# [c+L_A, ... ]
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, c+L_A, c+L_A]
	vpaddq	%ymm0, %ymm2, %ymm2		# outA
	vmovdqu	%ymm2, (%rdx)
	vpermq	$0xff, %ymm2, %ymm1		# c = outA[3] = c + sum(xA)

	vpermq	$0x55, %ymm3, %ymm0		# [L_B,L_B,L_B,L_B]
	vpaddq	%ymm1, %ymm0, %ymm0		# [c+L_B, ... ]
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, c+L_B, c+L_B]
	vpaddq	%ymm0, %ymm3, %ymm3		# outB
	vmovdqu	%ymm3, 32(%rdx)
	vpermq	$0xff, %ymm3, %ymm1		# c = outB[3] = running total

	add	$64, %rsi
	add	$64, %rdx
	sub	$8, %rdi
	cmp	$8, %rdi
	jae	.Lloop8

.Ltail8:					# 0 <= rdi < 8
	cmp	$4, %rdi
	jb	.Lscalar

.Lloop4:
	vmovdqu	(%rsi), %ymm2			# x
	vpslldq	$8, %ymm2, %ymm0
	vpaddq	%ymm0, %ymm2, %ymm2		# p = [x0, x0+x1, x2, x2+x3]
	vpermq	$0x55, %ymm2, %ymm0		# L = x0+x1
	vpaddq	%ymm1, %ymm0, %ymm0		# c + L
	vpblendd $0xF0, %ymm0, %ymm1, %ymm0	# [c, c, c+L, c+L]
	vpaddq	%ymm0, %ymm2, %ymm2		# out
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
	movq	%xmm1, %rax			# rax = c
.Lsloop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
