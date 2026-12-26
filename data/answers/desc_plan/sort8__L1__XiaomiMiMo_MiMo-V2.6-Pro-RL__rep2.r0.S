/*
 * void sort8(long n, long *a)
 *
 * Sorts every group of 8 consecutive 64-bit elements (long) of a[] in place
 * (n is a positive multiple of 8).  x86-64 Linux, System V ABI, AT&T syntax.
 * AVX2 only (no AVX-512, no calls, no stack usage).
 *
 * REGISTER LAYOUT FOR ONE GROUP g (64 bytes):
 *      ymm0 = a[8g+0 .. 8g+3]     (lane 0 = lowest address)
 *      ymm1 = a[8g+4 .. 8g+7]
 *
 * NETWORK (per group, fully branch free):
 *      1. sort4(ymm0) : (0,1)(2,3) | (0,2)(1,3) | (1,2)
 *      2. sort4(ymm1) : same
 *      3. ymm1 = reverse lanes (3,2,1,0)   ->  [asc | desc] is bitonic
 *      4. bitonic half cleaner, distance 4: min -> ymm0[i], max -> ymm1[i]
 *      5. bitonic merge of 4 in each half: (0,2)(1,3) | (0,1)(2,3)
 *
 * FIXES TO THE PLAN:
 *  - The 4 lane stage set {(0,2),(1,3)}{(0,1),(2,3)}{(0,2),(1,3)} of the plan
 *    is *not* a sorting network: [0,1,0,1] is a fixed point of it.  The
 *    network actually used is the minimal 5 comparator network of 4 inputs
 *      (0,1)(2,3) | (0,2)(1,3) | (1,2)
 *    (after stage 2 only lanes 1 and 2 can be unordered, so one last
 *     comparator at distance 2 completes the sort).  The comparator (1,2)
 *    crosses the 128 bit lane boundary, so it is realized with
 *    vpermq $0xD8 (swaps lanes 1,2 and keeps 0,3).
 *  - vppermq does not exist (that is AMD XOP); vpermq (AVX2) is used.
 *
 * PRIMITIVE (compare and swap of lane pair, min -> smaller index):
 *      w  = vpermq(C, x)        ; partner lanes (also used for the (1,2) swap)
 *      m  = vpcmpgtq(x, w)      ; x > w , all ones / all zeros per qword
 *      mm = m ^ M               ; M = all ones on the lanes that must get the
 *                               ; MAXIMUM instead of the minimum
 *      x  = vpblendvb(mm, w, x) ; takes w where mm is set
 *  AVX2 has no 64 bit vpminsq/vpmaxsq (AVX-512VL only), hence vpcmpgtq +
 *  vpblendvb.  A cross register compare/swap is the same primitive without
 *  the shuffle, with the two results kept in the two registers.
 */

	.text
	.globl	sort8
	.type	sort8, @function

	.p2align 5
sort8:
	# n must be a positive multiple of 8; guard against 0..7 and negatives
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$8, %rdi
	jb	.Ldone

	# constant lane masks, kept live across the whole loop (%ymm5..%ymm7)
	vmovdqa	.LM_d1(%rip), %ymm5	# qwords 1,3 = -1   (max lanes of d1 stage)
	vmovdqa	.LM_d2(%rip), %ymm6	# qwords 2,3 = -1   (max lanes of d2 stage)
	vmovdqa	.LM_mid(%rip), %ymm7	# qword  2   = -1   (max lane of (1,2))

	movq	%rdi, %rcx
	shrq	$3, %rcx		# number of 8 element groups
	movq	%rsi, %r8		# running pointer p

	.p2align 4
.Lgroup:
	vmovdqu	(%r8), %ymm0		# x0..x3
	vmovdqu	32(%r8), %ymm1		# x4..x7

	# ---------- sort4(ymm0) : (0,1)(2,3) ----------
	vpermq	$0xB1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

	# ---------- sort4(ymm0) : (0,2)(1,3) ----------
	vpermq	$0x4E, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpxor	%ymm6, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

	# ---------- sort4(ymm0) : (1,2) ----------
	vpermq	$0xD8, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpxor	%ymm7, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

	# ---------- sort4(ymm1) : (0,1)(2,3) ----------
	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

	# ---------- sort4(ymm1) : (0,2)(1,3) ----------
	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpxor	%ymm6, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

	# ---------- sort4(ymm1) : (1,2) ----------
	vpermq	$0xD8, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpxor	%ymm7, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

	# ---------- upper half descending -> bitonic 8 sequence ----------
	vpermq	$0x1B, %ymm1, %ymm1

	# ---------- half cleaner, distance 4: min -> ymm0, max -> ymm1 ----------
	vmovdqa	%ymm0, %ymm2
	vpcmpgtq %ymm1, %ymm0, %ymm3	# m = (x > y)
	vpblendvb %ymm3, %ymm1, %ymm0, %ymm0	# min
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1	# max (uses saved x)

	# ---------- bitonic merge of 4, low half: (0,2)(1,3) | (0,1)(2,3) ----------
	vpermq	$0x4E, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpxor	%ymm6, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

	vpermq	$0xB1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

	# ---------- bitonic merge of 4, high half: (0,2)(1,3) | (0,1)(2,3) ----------
	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpxor	%ymm6, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpxor	%ymm5, %ymm3, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

	# ---------- store the sorted group ----------
	vmovdqu	%ymm0, (%r8)
	vmovdqu	%ymm1, 32(%r8)

	addq	$64, %r8
	decq	%rcx
	jnz	.Lgroup

.Ldone:
	vzeroupper
	ret
	.size	sort8, .-sort8

	.section .rodata
	.p2align 5
.LM_d1:	.quad 0, -1, 0, -1		# max lanes of (0,1)(2,3) stage
.LM_d2:	.quad 0, 0, -1, -1		# max lanes of (0,2)(1,3) stage
.LM_mid:.quad 0, 0, -1, 0		# max lane  of the (1,2) stage
