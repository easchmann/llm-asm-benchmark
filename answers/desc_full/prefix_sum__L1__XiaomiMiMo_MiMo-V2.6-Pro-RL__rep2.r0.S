/*  void prefix_sum(long n, const long *a, long *out)
 *
 *  out[i] = a[0] + a[1] + ... + a[i]      (i = 0 .. n-1)
 *
 *  AVX2 implementation: data is processed 8 elements (two ymm registers)
 *  per iteration.  Inside each 4-element group an inclusive scan is built
 *  with a few shuffle/add instructions; the running total between groups is
 *  kept as a full-vector broadcast in %ymm15.
 *
 *  System V AMD64 ABI:  rdi = n, rsi = a, rdx = out
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	movq	%rdi, %r9		# r9 = n
	shrq	$3, %r9			# r9 = n / 8   (8-element blocks)
	andq	$7, %rdi		# rdi = n % 8  (scalar tail)

	vpxor	%ymm15, %ymm15, %ymm15	# ymm15 = [c,c,c,c], running total c = 0

	testq	%r9, %r9
	jz	.Ltail

	.p2align 4
.Lblock:
	/* ---- elements 0..3 of the 8-element block ------------------------- */
	vmovdqu		(%rsi), %ymm0		# v = [a0, a1, a2, a3]
	vpslldq		$8, %ymm0, %ymm1	# [0, a0, 0, a2]   (per 128-bit lane)
	vpaddq		%ymm1, %ymm0, %ymm0	# x = [a0, a0+a1, a2, a2+a3]
	vperm2i128	$0x08, %ymm0, %ymm0, %ymm2	# [0, 0, a0, a0+a1]
	vpunpckhqdq	%ymm2, %ymm2, %ymm2	# [0, 0, a0+a1, a0+a1]
	vpaddq		%ymm2, %ymm0, %ymm0	# local inclusive scan
	vpaddq		%ymm15, %ymm0, %ymm0	# + running total (broadcast)
	vmovdqu		%ymm0, (%rdx)		# out[i .. i+3]
	vpermq		$0xFF, %ymm0, %ymm15	# c = w0[3]  (broadcast)

	/* ---- elements 4..7 of the 8-element block ------------------------ */
	vmovdqu		32(%rsi), %ymm1		# v = [a4, a5, a6, a7]
	vpslldq		$8, %ymm1, %ymm2	# [0, a4, 0, a6]
	vpaddq		%ymm2, %ymm1, %ymm1	# x = [a4, a4+a5, a6, a6+a7]
	vperm2i128	$0x08, %ymm1, %ymm1, %ymm2	# [0, 0, a4, a4+a5]
	vpunpckhqdq	%ymm2, %ymm2, %ymm2	# [0, 0, a4+a5, a4+a5]
	vpaddq		%ymm2, %ymm1, %ymm1	# local inclusive scan
	vpaddq		%ymm15, %ymm1, %ymm1	# + running total of the first 4
	vmovdqu		%ymm1, 32(%rdx)		# out[i+4 .. i+7]
	vpermq		$0xFF, %ymm1, %ymm15	# c = w1[3]  (broadcast)

	lea		64(%rsi), %rsi
	lea		64(%rdx), %rdx
	decq		%r9
	jnz		.Lblock

	/* ---- scalar tail: at most 7 elements ----------------------------- */
.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone
	vmovq	%xmm15, %rcx		# scalar running total
.Ltail_loop:
	movq	(%rsi), %rax
	addq	%rax, %rcx
	movq	%rcx, (%rdx)
	lea	8(%rsi), %rsi
	lea	8(%rdx), %rdx
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
