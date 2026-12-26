/*
 * sort8(n, a) : sort a[0 .. n-1] in place.
 * n is a positive multiple of 8, a[] holds 64-bit signed longs.
 * Every block of 8 elements is sorted with the fixed 19-comparator
 * network NET given in the specification.
 *
 * x86-64 System V:  n in %rdi,  a in %rsi.
 * AVX/AVX2 only, no calls, everything is branch-free inside a block.
 *
 * Registers used in the vector body:
 *   ymm0 = A = (v0,v1,v2,v3)      ymm1 = B = (v4,v5,v6,v7)
 *   ymm2, ymm3 = operands X, Y of one compare stage
 *   ymm4, ymm5 = min / max
 *   ymm6 = 64-bit lane mask (all-ones if X < Y)
 *   ymm7 = zero (kept across the whole loop)
 *
 * 64-bit signed compare X < Y (no vpcmpgtq on AVX2):
 *   d = X - Y;  t = X ^ Y;  u = X ^ d;  o = t & u      (o = signed overflow)
 *   e = d ^ o;  g = e >> 63;  m = 0 - g
 *   m is 0xFFFF..FF in every lane where X < Y, zero elsewhere.
 *   min = m ? X : Y   max = m ? Y : X   (vblendvpd uses bit 63 of each lane)
 */

	.text
	.globl	sort8
	.type	sort8, @function

sort8:
	vpxor	%ymm7, %ymm7, %ymm7		# ymm7 = 0

	movq	%rdi, %rax
	shrq	$3, %rax			# %rax = number of 8-element blocks
	movq	%rsi, %rdx			# %rdx = pointer to the current block
	testq	%rax, %rax
	je	.Ltail

	.p2align 5
.Lblock:
	vmovdqu	(%rdx), %ymm0			# A = (v0,v1,v2,v3)
	vmovdqu	32(%rdx), %ymm1			# B = (v4,v5,v6,v7)

	/* ===== stage 1 : (0,1) (2,3) (4,5) (6,7) ===== */
	vpunpcklqdq %ymm1, %ymm0, %ymm2		# X = (v0,v4,v2,v6)
	vpunpckhqdq %ymm1, %ymm0, %ymm3		# Y = (v1,v5,v3,v7)
	vpsubq	%ymm3, %ymm2, %ymm4		# d = X - Y
	vpxor	%ymm3, %ymm2, %ymm5		# t = X ^ Y
	vpxor	%ymm4, %ymm2, %ymm6		# u = X ^ d
	vpand	%ymm5, %ymm6, %ymm6		# o = t & u (overflow bits)
	vpxor	%ymm6, %ymm4, %ymm6		# e = d ^ o  (true sign of X-Y)
	vpsrlq	$63, %ymm6, %ymm6		# g = 1 iff X < Y
	vpsubq	%ymm6, %ymm7, %ymm6		# m = -g
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vpunpcklqdq %ymm5, %ymm4, %ymm0		# A = (m0,M0,m2,M2)
	vpunpckhqdq %ymm5, %ymm4, %ymm1		# B = (m1,M1,m3,M3)

	/* ===== stage 2 : (0,2) (1,3) (4,6) (5,7) ===== */
	vperm2i128 $0x20, %ymm1, %ymm0, %ymm2	# X = (v0,v1,v4,v5)
	vperm2i128 $0x31, %ymm1, %ymm0, %ymm3	# Y = (v2,v3,v6,v7)
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vperm2i128 $0x20, %ymm5, %ymm4, %ymm0	# A = (m0,m1,M0,M1)
	vperm2i128 $0x31, %ymm5, %ymm4, %ymm1	# B = (m2,m3,M2,M3)

	/* ===== stage 3 : (1,2) =====  (inside A) */
	vpermq	$0x55, %ymm0, %ymm2		# X = A[1]
	vpermq	$0xAA, %ymm0, %ymm3		# Y = A[2]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min (broadcast)
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max (broadcast)
	vblendpd $0x02, %ymm4, %ymm0, %ymm0	# A[1] = min
	vblendpd $0x04, %ymm5, %ymm0, %ymm0	# A[2] = max

	/* ===== stage 3 : (5,6) =====  (inside B) */
	vpermq	$0x55, %ymm1, %ymm2		# X = B[1]
	vpermq	$0xAA, %ymm1, %ymm3		# Y = B[2]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x02, %ymm4, %ymm1, %ymm1	# B[1] = min
	vblendpd $0x04, %ymm5, %ymm1, %ymm1	# B[2] = max

	/* ===== stage 4 : (0,4) (1,5) (2,6) (3,7) ===== */
	vpsubq	%ymm1, %ymm0, %ymm4		# d = A - B
	vpxor	%ymm1, %ymm0, %ymm5		# t = A ^ B
	vpxor	%ymm4, %ymm0, %ymm6		# u = A ^ d
	vpand	%ymm5, %ymm6, %ymm6		# o = t & u
	vpxor	%ymm6, %ymm4, %ymm6		# e = d ^ o
	vpsrlq	$63, %ymm6, %ymm6		# g
	vpsubq	%ymm6, %ymm7, %ymm6		# m
	vblendvpd %ymm6, %ymm0, %ymm1, %ymm4	# min = m ? A : B
	vblendvpd %ymm6, %ymm1, %ymm0, %ymm5	# max = m ? B : A
	vmovdqa	%ymm4, %ymm0			# A = min (elements 0..3)
	vmovdqa	%ymm5, %ymm1			# B = max (elements 4..7)

	/* ===== stage 5 : (1,4) ===== */
	vpermq	$0x55, %ymm0, %ymm2		# X = A[1]
	vpermq	$0x00, %ymm1, %ymm3		# Y = B[0]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x02, %ymm4, %ymm0, %ymm0	# A[1] = min
	vblendpd $0x01, %ymm5, %ymm1, %ymm1	# B[0] = max

	/* ===== stage 5 : (3,6) ===== */
	vpermq	$0xFF, %ymm0, %ymm2		# X = A[3]
	vpermq	$0xAA, %ymm1, %ymm3		# Y = B[2]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x08, %ymm4, %ymm0, %ymm0	# A[3] = min
	vblendpd $0x04, %ymm5, %ymm1, %ymm1	# B[2] = max

	/* ===== stage 6 : (2,4) ===== */
	vpermq	$0xAA, %ymm0, %ymm2		# X = A[2]
	vpermq	$0x00, %ymm1, %ymm3		# Y = B[0]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x04, %ymm4, %ymm0, %ymm0	# A[2] = min
	vblendpd $0x01, %ymm5, %ymm1, %ymm1	# B[0] = max

	/* ===== stage 6 : (3,5) ===== */
	vpermq	$0xFF, %ymm0, %ymm2		# X = A[3]
	vpermq	$0x55, %ymm1, %ymm3		# Y = B[1]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x08, %ymm4, %ymm0, %ymm0	# A[3] = min
	vblendpd $0x02, %ymm5, %ymm1, %ymm1	# B[1] = max

	/* ===== stage 7 : (3,4) ===== */
	vpermq	$0xFF, %ymm0, %ymm2		# X = A[3]
	vpermq	$0x00, %ymm1, %ymm3		# Y = B[0]
	vpsubq	%ymm3, %ymm2, %ymm4
	vpxor	%ymm3, %ymm2, %ymm5
	vpxor	%ymm4, %ymm2, %ymm6
	vpand	%ymm5, %ymm6, %ymm6
	vpxor	%ymm6, %ymm4, %ymm6
	vpsrlq	$63, %ymm6, %ymm6
	vpsubq	%ymm6, %ymm7, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm3, %ymm4	# min
	vblendvpd %ymm6, %ymm3, %ymm2, %ymm5	# max
	vblendpd $0x08, %ymm4, %ymm0, %ymm0	# A[3] = min
	vblendpd $0x01, %ymm5, %ymm1, %ymm1	# B[0] = max

	vmovdqu	%ymm0, (%rdx)
	vmovdqu	%ymm1, 32(%rdx)
	addq	$64, %rdx			# next block of 8 longs
	decq	%rax
	jne	.Lblock

/* Defensive tail: only reached if n is not a multiple of 8 (never
 * happens for the documented input).  %rdx points at the first
 * element that was not covered by an 8-element block, %rdi = n. */
.Ltail:
	movq	%rdi, %rcx
	andq	$7, %rcx			# rcx = number of leftover elements
	cmpq	$2, %rcx
	jb	.Ldone
	leaq	(%rdx,%rcx,8), %r8		# end of the leftover region
	leaq	8(%rdx), %r9			# insertion scan pointer
.Louter:
	cmpq	%r8, %r9
	jae	.Ldone
	movq	(%r9), %r10			# key = a[i]
	movq	%r9, %r11			# j = i
.Linner:
	cmpq	%rdx, %r11
	jbe	.Lplace				# reached the front of the region
	movq	-8(%r11), %rax			# a[j-1]
	cmpq	%r10, %rax
	jle	.Lplace				# a[j-1] <= key -> place
	movq	%rax, (%r11)			# shift right
	subq	$8, %r11
	jmp	.Linner
.Lplace:
	movq	%r10, (%r11)
	addq	$8, %r9
	jmp	.Louter

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
