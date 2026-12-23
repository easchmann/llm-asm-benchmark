# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each keys[j] store into idx[j] the index of the first element of the
# non-decreasing array sorted[] which is not smaller than keys[j], or n.
#
# Strategy: binary search with the strict test "sorted[mid] < key", which lands
# on the first element that is not smaller (duplicates handled correctly).
# Four independent binary searches of four keys are executed in parallel in one
# 256-bit vector (4 x int64); the four candidates are fetched with one
# vpgatherqq. A scalar search handles the q & 3 remaining keys.
#
# Both loops run a fixed number of steps for the vector path (bit length of n)
# and rely on the invariant "values below lo are < key, values at or above hi
# are >= key"; after bit-length(n) steps lo == hi == result.
#
# Nothing is pushed/popped: only caller-saved registers are used, no stack
# frame is needed and no other function is called.
#
# Syntax: GNU assembler, AT&T, x86-64, System V ABI, AVX/AVX2 (no AVX-512).

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# rdi = n,  rsi = sorted,  rdx = q,  rcx = keys,  r8 = idx
	#
	# Long lived state:
	#   r9     = n
	#   rsi    = base of sorted (base of the gathers)
	#   rcx    = cursor over keys
	#   r8     = cursor over idx
	#   rdx    = number of vector groups (q >> 2)
	#   rdi    = scalar tail length (q & 3)
	#   r10    = number of binary search steps = bit length of n
	#   ymm15  = broadcast(n), ymm14 = broadcast(1)
	movq	%rdi, %r9
	movq	%rdx, %rdi
	shrq	$2, %rdx
	andq	$3, %rdi

	# n >= 1, so bsr(n) is defined and B = bsr(n)+1 is in [1,63].
	bsrq	%r9, %r10
	incq	%r10

	movq	$1, %rax
	vmovq	%rax, %xmm14
	vpbroadcastq	%xmm14, %ymm14		# ymm14 = 1
	vmovq	%r9, %xmm15
	vpbroadcastq	%xmm15, %ymm15		# ymm15 = n

	# ---------------- vector path: 4 keys at a time ----------------
	testq	%rdx, %rdx
	jz	.Lafter_vector

.Lgroup:
	vmovdqu		(%rcx), %ymm13		# ymm13 = the 4 keys
	vpxor		%ymm12, %ymm12, %ymm12	# ymm12 = lo = 0
	vmovdqa		%ymm15, %ymm11		# ymm11 = hi = n
	movq		%r10, %r11		# fixed trip count = B

.Lsearch:
	# r = hi - lo ; half = r >> 1 ; mid = lo + half  (always lo <= mid <= hi)
	vpsubq		%ymm12, %ymm11, %ymm10
	vpsrlq		$1, %ymm10, %ymm10
	vpaddq		%ymm12, %ymm10, %ymm10	# ymm10 = mid

	# ymm9 = per-lane all-ones where (mid < n); lanes already converged at
	# lo == hi == n have mid == n and are masked out before the load.
	vpcmpgtq	%ymm10, %ymm15, %ymm9

	# gather index = mid, forced to 0 on masked lanes (always in bounds)
	vpand		%ymm9, %ymm10, %ymm8

	# vpgatherqq requires distinct index/mask/dest registers and clobbers
	# the mask register, so the all-ones gather mask is built every iteration.
	vpcmpeqq	%ymm5, %ymm5, %ymm5
	vpgatherqq	%ymm5, (%rsi, %ymm8, 8), %ymm6	# ymm6 = sorted[mid]

	# lt = (value < key) == (key > value), cond = lt & (mid < n)
	vpcmpgtq	%ymm6, %ymm13, %ymm7
	vpand		%ymm9, %ymm7, %ymm5

	vpaddq		%ymm14, %ymm10, %ymm4	# ymm4 = mid + 1

	# lo = cond ? mid + 1 : lo ; hi = cond ? hi : mid
	# (cond is all-ones/all-zeros per 64-bit lane, so per-byte blend
	#  selects consistently per qword.)
	vpblendvb	%ymm5, %ymm4, %ymm12, %ymm12
	vpblendvb	%ymm5, %ymm11, %ymm10, %ymm11

	decq		%r11
	jnz		.Lsearch

	# B steps shrink hi-lo to 0, so ymm12 == the wanted indices here.
	vmovdqu		%ymm12, (%r8)		# store 4 results
	addq		$32, %rcx
	addq		$32, %r8
	decq		%rdx
	jnz		.Lgroup

	# ---------------- scalar path: remaining q & 3 keys ----------------
.Lafter_vector:
	testq	%rdi, %rdi
	jz	.Ldone

.Ltail:
	xorq	%rax, %rax		# lo = 0
	movq	%r9, %rdx		# hi = n

.Ltail_search:
	# run until lo == hi (always reached in <= B steps)
	cmpq	%rax, %rdx
	jbe	.Ltail_done

	movq	%rdx, %r11
	subq	%rax, %r11		# r := hi - lo
	shrq	%r11			# half = r >> 1
	addq	%rax, %r11		# mid = lo + half,  lo <= mid < hi <= n
					# so the load below is always in bounds
	movq	(%rsi, %r11, 8), %r10	# value = sorted[mid]
	cmpq	(%rcx), %r10		# flags = value - key
	leaq	1(%r11), %r10		# r10 = mid + 1 (lea leaves flags intact)
	cmovl	%r10, %rax		# if (value < key)  lo = mid + 1
	cmovge	%r11, %rdx		# else              hi = mid
	jmp	.Ltail_search

.Ltail_done:
	movq	%rax, (%r8)		# idx[j] = lo
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdi
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	lower_bound, .-lower_bound
