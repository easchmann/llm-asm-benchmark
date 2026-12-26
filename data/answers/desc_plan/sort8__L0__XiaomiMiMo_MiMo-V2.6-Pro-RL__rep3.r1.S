#
# void sort8(long n, long *a);
#
# Applies the 19-comparator 8-element network of the reference C function
# to every group of eight adjacent longs of the array, in place.
#
# System V AMD64:  rdi = n,  rsi = a
#
#   ymm0 (A) = v[0..3] of the current group   (bytes  0(%rsi) .. 31(%rsi))
#   ymm1 (B) = v[4..7] of the current group   (bytes 32(%rsi) .. 63(%rsi))
#   ymm2 = scratch : T (swapped lanes) / C (broadcast of lane i)
#   ymm3 = scratch : G (compare mask) / D (broadcast of lane j)
#   ymm4 = scratch : MN (min)
#   ymm5 = scratch : MX (max)
#   ymm6 = scratch : MX (cross comparators of different lanes)
#   r8   = one past the last element of the last complete group of 8
#   rsi  = running group pointer
#
# Operand order used (GNU as, AT&T):
#   vpcmpgtq    %b,%a,%dst              -> dst = signed per-lane (a > b)
#   vblendvpd   %mask,%then,%else,%dst  -> dst = (mask sign set) ? then : else
#   vpblendd    $imm,%then,%else,%dst   -> 32-bit lanes with an imm bit set come
#                                          from "then", the remaining from "else"
#   vpermq      $imm,%src,%dst          -> dst lane k = src lane ((imm>>2k)&3)
#
# No stack usage, no calls, no callee-saved register touched.  Only AVX/AVX2
# instructions are used (no AVX-512).
#

	.text
	.globl	sort8
	.type	sort8,@function
	.p2align 5
sort8:
	# rdi = n, rsi = a
	andq	$-8, %rdi			# only complete groups of 8 (n & ~7)
	leaq	(%rsi,%rdi,8), %r8		# end = a + 8*(n & ~7)
	cmpq	%r8, %rsi
	jae	.Ldone				# nothing to do (in particular n < 8)

	.p2align 5
.Lgroup:
	vmovdqu	(%rsi), %ymm0			# A = v[0..3]
	vmovdqu	32(%rsi), %ymm1			# B = v[4..7]

	# ---------- NET[0] = (0,1) : A lanes 0,1 ----------
	vpermq	$0xe1, %ymm0, %ymm2		# T = A with lanes 0 and 1 swapped
	vpcmpgtq %ymm2, %ymm0, %ymm3		# G = (A > T) per 64-bit lane
	vblendvpd %ymm3, %ymm2, %ymm0, %ymm4	# MN = min(A,T)
	vblendvpd %ymm3, %ymm0, %ymm2, %ymm5	# MX = max(A,T)
	vpblendd	$0x03, %ymm4, %ymm5, %ymm0	# A[0]=min, A[1]=max

	# ---------- NET[1] = (2,3) : A lanes 2,3 ----------
	vpermq	$0xb4, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0x30, %ymm4, %ymm5, %ymm0	# A[2]=min, A[3]=max

	# ---------- NET[2] = (4,5) : B lanes 0,1 ----------
	vpermq	$0xe1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x03, %ymm4, %ymm5, %ymm1	# B[0]=min, B[1]=max

	# ---------- NET[3] = (6,7) : B lanes 2,3 ----------
	vpermq	$0xb4, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x30, %ymm4, %ymm5, %ymm1	# B[2]=min, B[3]=max

	# ---------- NET[4] = (0,2) : A lanes 0,2 ----------
	vpermq	$0xc6, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0x03, %ymm4, %ymm5, %ymm0	# A[0]=min, A[2]=max

	# ---------- NET[5] = (1,3) : A lanes 1,3 ----------
	vpermq	$0x6c, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0x0c, %ymm4, %ymm5, %ymm0	# A[1]=min, A[3]=max

	# ---------- NET[6] = (4,6) : B lanes 0,2 ----------
	vpermq	$0xc6, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x03, %ymm4, %ymm5, %ymm1	# B[0]=min, B[2]=max

	# ---------- NET[7] = (5,7) : B lanes 1,3 ----------
	vpermq	$0x6c, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x0c, %ymm4, %ymm5, %ymm1	# B[1]=min, B[3]=max

	# ---------- NET[8] = (1,2) : A lanes 1,2 ----------
	vpermq	$0xd8, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0x0c, %ymm4, %ymm5, %ymm0	# A[1]=min, A[2]=max

	# ---------- NET[9] = (5,6) : B lanes 1,2 ----------
	vpermq	$0xd8, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x0c, %ymm4, %ymm5, %ymm1	# B[1]=min, B[2]=max

	# ---------- NET[10] = (0,4) : A lane0 vs B lane0 (same lane index) ----
	vpcmpgtq %ymm1, %ymm0, %ymm3		# G = (A > B) per lane
	vblendvpd %ymm3, %ymm1, %ymm0, %ymm4	# MN = min(A,B)
	vblendvpd %ymm3, %ymm0, %ymm1, %ymm5	# MX = max(A,B)
	vpblendd	$0x03, %ymm4, %ymm0, %ymm0	# A[0] = min
	vpblendd	$0x03, %ymm5, %ymm1, %ymm1	# B[0] = max

	# ---------- NET[11] = (3,7) : A lane3 vs B lane3 ---------------------
	vpcmpgtq %ymm1, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm1, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm1, %ymm5
	vpblendd	$0xc0, %ymm4, %ymm0, %ymm0	# A[3] = min
	vpblendd	$0xc0, %ymm5, %ymm1, %ymm1	# B[3] = max

	# ---------- NET[12] = (1,5) : A lane1 vs B lane1 ---------------------
	vpcmpgtq %ymm1, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm1, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm1, %ymm5
	vpblendd	$0x0c, %ymm4, %ymm0, %ymm0	# A[1] = min
	vpblendd	$0x0c, %ymm5, %ymm1, %ymm1	# B[1] = max

	# ---------- NET[13] = (2,6) : A lane2 vs B lane2 ---------------------
	vpcmpgtq %ymm1, %ymm0, %ymm3
	vblendvpd %ymm3, %ymm1, %ymm0, %ymm4
	vblendvpd %ymm3, %ymm0, %ymm1, %ymm5
	vpblendd	$0x30, %ymm4, %ymm0, %ymm0	# A[2] = min
	vpblendd	$0x30, %ymm5, %ymm1, %ymm1	# B[2] = max

	# ---------- NET[14] = (1,4) : A lane1 vs B lane0 (different lanes) ---
	vpermq	$0x55, %ymm0, %ymm2		# C = broadcast A[1] (=v1)
	vpermq	$0x00, %ymm1, %ymm3		# D = broadcast B[0] (=v4)
	vpcmpgtq %ymm3, %ymm2, %ymm4		# G = (C > D)  (uniform mask)
	vblendvpd %ymm4, %ymm3, %ymm2, %ymm5	# MN = min(v1,v4) (uniform)
	vblendvpd %ymm4, %ymm2, %ymm3, %ymm6	# MX = max(v1,v4) (uniform)
	vpblendd	$0x0c, %ymm5, %ymm0, %ymm0	# A[1] = min
	vpblendd	$0x03, %ymm6, %ymm1, %ymm1	# B[0] = max

	# ---------- NET[15] = (3,6) : A lane3 vs B lane2 ---------------------
	vpermq	$0xff, %ymm0, %ymm2		# C = broadcast A[3] (=v3)
	vpermq	$0xaa, %ymm1, %ymm3		# D = broadcast B[2] (=v6)
	vpcmpgtq %ymm3, %ymm2, %ymm4
	vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
	vblendvpd %ymm4, %ymm2, %ymm3, %ymm6
	vpblendd	$0xc0, %ymm5, %ymm0, %ymm0	# A[3] = min
	vpblendd	$0x30, %ymm6, %ymm1, %ymm1	# B[2] = max

	# ---------- NET[16] = (2,4) : A lane2 vs B lane0 ---------------------
	vpermq	$0xaa, %ymm0, %ymm2		# C = broadcast A[2] (=v2)
	vpermq	$0x00, %ymm1, %ymm3		# D = broadcast B[0] (=v4)
	vpcmpgtq %ymm3, %ymm2, %ymm4
	vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
	vblendvpd %ymm4, %ymm2, %ymm3, %ymm6
	vpblendd	$0x30, %ymm5, %ymm0, %ymm0	# A[2] = min
	vpblendd	$0x03, %ymm6, %ymm1, %ymm1	# B[0] = max

	# ---------- NET[17] = (3,5) : A lane3 vs B lane1 ---------------------
	vpermq	$0xff, %ymm0, %ymm2		# C = broadcast A[3] (=v3)
	vpermq	$0x55, %ymm1, %ymm3		# D = broadcast B[1] (=v5)
	vpcmpgtq %ymm3, %ymm2, %ymm4
	vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
	vblendvpd %ymm4, %ymm2, %ymm3, %ymm6
	vpblendd	$0xc0, %ymm5, %ymm0, %ymm0	# A[3] = min
	vpblendd	$0x0c, %ymm6, %ymm1, %ymm1	# B[1] = max

	# ---------- NET[18] = (3,4) : A lane3 vs B lane0 ---------------------
	vpermq	$0xff, %ymm0, %ymm2		# C = broadcast A[3] (=v3)
	vpermq	$0x00, %ymm1, %ymm3		# D = broadcast B[0] (=v4)
	vpcmpgtq %ymm3, %ymm2, %ymm4
	vblendvpd %ymm4, %ymm3, %ymm2, %ymm5
	vblendvpd %ymm4, %ymm2, %ymm3, %ymm6
	vpblendd	$0xc0, %ymm5, %ymm0, %ymm0	# A[3] = min
	vpblendd	$0x03, %ymm6, %ymm1, %ymm1	# B[0] = max

	vmovdqu	%ymm0, (%rsi)			# write v[0..3] back
	vmovdqu	%ymm1, 32(%rsi)			# write v[4..7] back

	addq	$64, %rsi			# next group of 8 longs
	cmpq	%r8, %rsi
	jb	.Lgroup

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
