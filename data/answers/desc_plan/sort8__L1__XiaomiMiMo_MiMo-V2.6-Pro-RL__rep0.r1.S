/* ===========================================================================
 *  sort8.S -- sort every group of 8 consecutive signed 64-bit values in place
 *
 *      void sort8(long n, long *a);
 *
 *  System V AMD64 ABI : n in %rdi, a in %rsi, return value void.
 *  GNU assembler, AT&T syntax, x86-64 + AVX/AVX2 (explicitly NO AVX-512).
 *  No calls, no stack frame, no static data, no callee-saved register used.
 *
 *  Loop bound:
 *      groups = floor(n/8) is carried in %rcx as a down counter.
 *      For the contracted inputs (n > 0 and n a multiple of 8) that is
 *      exactly n/8 iterations.  n <= 0 returns immediately and 0 < n < 8
 *      gives 0 iterations.  Only complete 64-byte groups are read/written,
 *      so no access outside a[0 .. n-1] can ever happen.
 *
 *  Per 64-byte group:
 *      ymm0 = A = a[8g+0..3]
 *      ymm1 = B = a[8g+4..7]
 *      1) 4-element sorting network on A   -> ascending
 *      2) 4-element sorting network on B   -> ascending
 *      3) vpermq $0x1B reverses B          -> descending
 *         A || B is now a bitonic sequence (up then down).
 *      4) 3-stage bitonic merge, half-cleaners on lane distances 4, 2 and 1,
 *         every comparator "min to the lower lane".
 *      5) store A and B.  After the merge A holds the 4 smallest values in
 *         ascending order and B the 4 largest ones in ascending order, so
 *         a[8g+0 .. 8g+7] is fully sorted.
 *
 *  Compare-exchange of a pair of lanes (the pair is duplicated in lo/hi):
 *      t  = vpermq(y, imm)        bring the partner lane next to the lane
 *      m  = vpcmpgtq(y, t)        m = -1 in a lane  <=>  y > t  (signed)
 *      s  = (y ^ t) & m
 *      lo = y ^ s   = min(y,t)    hi = t ^ s = max(y,t)
 *  The min/max pair is built with xor/and (bit select) instead of vpblendvb
 *  so that correctness does not depend on the operand-order convention of
 *  the variable-blend instructions.  Lanes that map to themselves under the
 *  permute compare equal to themselves and stay untouched.
 *
 *  Reassembly of one comparator (lo and hi duplicate the pair across its
 *  two lanes, `vblendpd` picks the second AT&T operand in lanes whose imm8
 *  bit is 1):
 *      P1 pairs (0,1),(2,3) : vpermq imm 0xB1,  vblendpd $0xA
 *                          -> y = [lo hi lo hi]  = [min01 max01 min23 max23]
 *      P2 pairs (0,2),(1,3) : vpermq imm 0x4E,  vblendpd $0xC
 *                          -> y = [lo lo hi hi]  = [min02 min13 max02 max13]
 *      P3 pair   (1,2)      : vpermq imm 0xD8,  vblendpd $0x4
 *                          -> y = [lo lo hi lo]  = [y0 min12 max12 y3]
 *  The 4-element ascending network is P1, P2, P3 with "min to lower lane".
 * ========================================================================= */

	.text
	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi			# n <= 0 : nothing to do
	jle	.Ldone
	movq	%rdi, %rcx
	shrq	$3, %rcx			# groups = n / 8
	je	.Ldone				# 0 < n < 8 : nothing to do

	.p2align 4
.Lgroup:
	# ======================= load one 64-byte group ========================
	vmovdqu		(%rsi), %ymm0		# A = a[8g+0..3]
	vmovdqu		32(%rsi), %ymm1		# B = a[8g+4..7]

	# ==================== sort A ascending (P1,P2,P3) ====================
	# --- P1 : compare-exchange (0,1) and (2,3) ---
	vpermq		$0xB1, %ymm0, %ymm2		# t = [A1 A0 A3 A2]
	vpcmpgtq	%ymm2, %ymm0, %ymm5		# m = A > t
	vpxor		%ymm2, %ymm0, %ymm6		# u = A ^ t
	vpand		%ymm5, %ymm6, %ymm6		# s = (A ^ t) & m
	vpxor		%ymm6, %ymm0, %ymm3		# lo = min pairs  (duplicated)
	vpxor		%ymm6, %ymm2, %ymm4		# hi = max pairs  (duplicated)
	vblendpd	$0xA, %ymm4, %ymm3, %ymm0	# [min01 max01 min23 max23]
	# --- P2 : compare-exchange (0,2) and (1,3) ---
	vpermq		$0x4E, %ymm0, %ymm2		# t = [A2 A3 A0 A1]
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor		%ymm2, %ymm0, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm0, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xC, %ymm4, %ymm3, %ymm0	# [min02 min13 max02 max13]
	# --- P3 : compare-exchange (1,2) ---
	vpermq		$0xD8, %ymm0, %ymm2		# t = [A0 A2 A1 A3]
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor		%ymm2, %ymm0, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm0, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0x4, %ymm4, %ymm3, %ymm0	# [A0 min12 max12 A3] ascending

	# ==================== sort B ascending (P1,P2,P3) ====================
	# --- P1 : compare-exchange (0,1) and (2,3) ---
	vpermq		$0xB1, %ymm1, %ymm2		# t = [B1 B0 B3 B2]
	vpcmpgtq	%ymm2, %ymm1, %ymm5		# m = B > t
	vpxor		%ymm2, %ymm1, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm1, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xA, %ymm4, %ymm3, %ymm1	# [min01 max01 min23 max23]
	# --- P2 : compare-exchange (0,2) and (1,3) ---
	vpermq		$0x4E, %ymm1, %ymm2		# t = [B2 B3 B0 B1]
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor		%ymm2, %ymm1, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm1, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xC, %ymm4, %ymm3, %ymm1	# [min02 min13 max02 max13]
	# --- P3 : compare-exchange (1,2) ---
	vpermq		$0xD8, %ymm1, %ymm2		# t = [B0 B2 B1 B3]
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor		%ymm2, %ymm1, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm1, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0x4, %ymm4, %ymm3, %ymm1	# [B0 min12 max12 B3] ascending

	# ---------- reverse B : now A||B is bitonic (up then down) -----------
	vpermq		$0x1B, %ymm1, %ymm1		# B = [B3 B2 B1 B0] descending

	# ================ bitonic merge (min to lower lane) ==================
	# --- half-cleaner 1 : pairs (i, i+4), i.e. lanes of A vs lanes of B ---
	vpcmpgtq	%ymm1, %ymm0, %ymm5		# m = A > B
	vpxor		%ymm1, %ymm0, %ymm6		# u = A ^ B
	vpand		%ymm5, %ymm6, %ymm6		# s = (A ^ B) & m
	vpxor		%ymm6, %ymm0, %ymm0		# A = min(A,B)   (4 smallest)
	vpxor		%ymm6, %ymm1, %ymm1		# B = max(A,B)   (4 largest)

	# --- half-cleaner 2 : pairs (i, i+2) inside each register (P2) ---
	vpermq		$0x4E, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor		%ymm2, %ymm0, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm0, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xC, %ymm4, %ymm3, %ymm0

	vpermq		$0x4E, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor		%ymm2, %ymm1, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm1, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xC, %ymm4, %ymm3, %ymm1

	# --- half-cleaner 3 : pairs (i, i+1) inside each register (P1) ---
	vpermq		$0xB1, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor		%ymm2, %ymm0, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm0, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xA, %ymm4, %ymm3, %ymm0

	vpermq		$0xB1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor		%ymm2, %ymm1, %ymm6
	vpand		%ymm5, %ymm6, %ymm6
	vpxor		%ymm6, %ymm1, %ymm3
	vpxor		%ymm6, %ymm2, %ymm4
	vblendpd	$0xA, %ymm4, %ymm3, %ymm1

	# ================= store the sorted 64-byte group ====================
	vmovdqu		%ymm0, (%rsi)
	vmovdqu		%ymm1, 32(%rsi)

	addq		$64, %rsi		# next group
	decq		%rcx
	jnz		.Lgroup

	vzeroupper				# be kind to SSE code in the caller
.Ldone:
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
