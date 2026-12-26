/* ===========================================================================
 *  sort8.S — sort each group of 8 consecutive 64-bit signed elements in place
 *
 *      void sort8(long n, long *a);
 *
 *  System V AMD64 ABI : n in %rdi, a in %rsi (returned void).
 *  GNU assembler, AT&T syntax, x86-64 + AVX/AVX2 (explicitly NO AVX-512).
 *
 *  Constraints honoured:
 *    - .globl sort8, no other symbols, no calls, no static data, no stack frame
 *    - no callee-saved register is touched (%rsp is never modified)
 *    - only the n elements of a are read/written, in 64-byte group blocks
 *    - n is a runtime value; no constant size is ever assumed
 *
 *  Loop bound (fixed relative to the sketch in the plan):
 *    The group count is groups = n/8, carried in %rcx as a DOWN COUNTER.
 *    This is exact for every n>0 and it can never process a partial group:
 *    for 0 < n < 8 the counter is 0 and nothing is touched, and for a
 *    defensive run with n not a multiple of 8 exactly floor(n/8) complete
 *    groups are processed (a byte-end-address "do-while" would over-run
 *    there, so the counter is used instead).
 *
 *  Algorithm, per 64-byte group:
 *      A = [x0 x1 x2 x3]   (element 8g+0..3)   in ymm0
 *      B = [x4 x5 x6 x7]   (element 8g+4..7)   in ymm1
 *      lane i of a vector holds one element (64-bit lanes).
 *    1. 4-element sorting network on A, every comparator "min to lower lane"
 *       => A ascending.
 *    2. the SAME network on B with every comparator reversed
 *       ("max to lower lane") => B descending, hence A||B is bitonic.
 *    3. standard bitonic merge with the three half-cleaners (lane distances
 *       4, 2 and 1), every comparator "min to lower lane"
 *       => A holds the 4 smallest ascending, B the 4 largest ascending,
 *       so the two stores write a fully ascending block of 8.
 *
 *  Compare-exchange of a lane pair:  AVX2 has no packed signed 64-bit min/max
 *  (vpminsq/vpmaxsq are AVX-512VL and are forbidden), so every pair is done
 *  with the uniform 5-instruction pattern
 *      t    = vpermq(y, imm)        bring the partner lanes next to each lane
 *      mask = vpcmpgtq(y, t)        all-ones lanes where y > t
 *      lo   = vpblendvb(mask,t,y)   per-lane minimum   (t where y>t)
 *      hi   = vpblendvb(mask,y,t)   per-lane maximum   (y where y>t)
 *      y    = select(lo, hi)        put both members back into canonical lanes
 *  lanes that map to themselves under the permute compare equal and stay put.
 *
 *  Patterns used:
 *    P1: pairs (0,1),(2,3)  permq imm 0xB1  -> t=[y1,y0,y3,y2]
 *                    reassemble with vpunpcklpd:  y=[lo0,hi0,lo2,hi2]
 *                    (min to lower)  / [hi0,lo0,hi2,lo2] (max to lower)
 *    P2: pairs (0,2),(1,3)  permq imm 0x4E  -> t=[y2,y3,y0,y1]
 *                    reassemble with vperm2i128 0x20: y=[lo0,lo1,hi0,hi1]
 *                    (min to lower)  / [hi0,hi1,lo0,lo1] (max to lower)
 *    P3: pair   (1,2)       permq imm 0xD8  -> t=[y0,y2,y1,y3]
 *                    reassemble with vblendpd 4:  y=[lo0,lo1,hi2,lo3]
 *                    (min to lower)  / [hi0,hi1,lo2,hi3] (max to lower)
 *  Ordering of vectors in the AT&T mnemonics below: the printed operands are
 *  the reverse of Intel order, i.e. e.g.
 *      vpblendvb %m, %b, %a, %d   ==  VPBLENDVB d, a, b, m  (d= a if m else b)
 *      vpcmpgtq  %b, %a, %d       ==  VPCMPGTQ  d, a, b     (d = a > b)
 * ========================================================================= */

	.text
	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi		# n <= 0 : nothing to do
	jle	.Lret
	movq	%rdi, %rcx
	shrq	$3, %rcx		# %rcx = groups = n / 8  (>= 0)
	testq	%rcx, %rcx		# 1 <= n <= 7 : zero groups, nothing to do
	jz	.Lret

	.p2align 4
.Lloop:
	# ---------------- load the 64-byte group ----------------
	vmovdqu	(%rsi), %ymm0		# A = [x0 x1 x2 x3]
	vmovdqu	32(%rsi), %ymm1		# B = [x4 x5 x6 x7]

	# ======= sort A ascending: (0,1)(2,3) / (0,2)(1,3) / (1,2) =======
	# --- P1: compare-exchange (0,1),(2,3), min to lower lane ---
	vpermq		$0xB1, %ymm0, %ymm2		# t = [A1 A0 A3 A2]
	vpcmpgtq	%ymm2, %ymm0, %ymm5		# mask = A > t
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm3	# lo = min
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm4	# hi = max
	vpunpcklpd	%ymm4, %ymm3, %ymm0		# [min01 max01 min23 max23]
	# --- P2: compare-exchange (0,2),(1,3), min to lower lane ---
	vpermq		$0x4E, %ymm0, %ymm2		# t = [A2 A3 A0 A1]
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm4	# hi
	vperm2i128	$0x20, %ymm4, %ymm3, %ymm0	# [min02 min13 max02 max13]
	# --- P3: compare-exchange (1,2), min to lower lane ---
	vpermq		$0xD8, %ymm0, %ymm2		# t = [A0 A2 A1 A3]
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm4	# hi
	vblendpd	$4, %ymm4, %ymm3, %ymm0		# [A0 min12 max12 A3]

	# ======= sort B descending (mirrored network, max to lower) =======
	# --- P1: (0,1),(2,3) mirrored ---
	vpermq		$0xB1, %ymm1, %ymm2		# t = [B1 B0 B3 B2]
	vpcmpgtq	%ymm2, %ymm1, %ymm5		# mask = B > t
	vpblendvb	%ymm5, %ymm1, %ymm2, %ymm3	# lo = min
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm4	# hi = max
	vpunpcklpd	%ymm3, %ymm4, %ymm1		# [max01 min01 max23 min23]
	# --- P2: (0,2),(1,3) mirrored ---
	vpermq		$0x4E, %ymm1, %ymm2		# t = [B2 B3 B0 B1]
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpblendvb	%ymm5, %ymm1, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm4	# hi
	vperm2i128	$0x20, %ymm3, %ymm4, %ymm1	# [max02 max13 min02 min13]
	# --- P3: (1,2) mirrored ---
	vpermq		$0xD8, %ymm1, %ymm2		# t = [B0 B2 B1 B3]
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpblendvb	%ymm5, %ymm1, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm4	# hi
	vblendpd	$4, %ymm3, %ymm4, %ymm1		# [B0 max12 min12 B3]

	# ================= bitonic merge: A ++ B is bitonic =================
	# --- half-cleaner 1: pairs (i, i+4), min to lower ---
	vpcmpgtq	%ymm1, %ymm0, %ymm5		# mask = A > B
	vpblendvb	%ymm5, %ymm1, %ymm0, %ymm4	# hi = max(A,B)
	vpblendvb	%ymm5, %ymm0, %ymm1, %ymm3	# lo = min(A,B)
	vmovdqa		%ymm3, %ymm0			# A = min  (4 smallest)
	vmovdqa		%ymm4, %ymm1			# B = max  (4 largest)
	# --- half-cleaner 2: pairs (i, i+2) inside each register (P2, min) ---
	vpermq		$0x4E, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm4	# hi
	vperm2i128	$0x20, %ymm4, %ymm3, %ymm0
	vpermq		$0x4E, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpblendvb	%ymm5, %ymm1, %ymm2, %ymm3
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm4
	vperm2i128	$0x20, %ymm4, %ymm3, %ymm1
	# --- half-cleaner 3: pairs (i, i+1) inside each register (P1, min) ---
	vpermq		$0xB1, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm3	# lo
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm4	# hi
	vpunpcklpd	%ymm4, %ymm3, %ymm0
	vpermq		$0xB1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpblendvb	%ymm5, %ymm1, %ymm2, %ymm3
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm4
	vpunpcklpd	%ymm4, %ymm3, %ymm1

	# ---------------- store the sorted group ----------------
	vmovdqu		%ymm0, (%rsi)
	vmovdqu		%ymm1, 32(%rsi)

	addq	$64, %rsi		# next group
	decq	%rcx
	jnz	.Lloop

	vzeroupper			# be kind to SSE code in the caller
.Lret:
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
