#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
#   %rdi = n        %rsi = sorted      %rdx = q      %rcx = keys      %r8 = idx
#
# For every key t: idx[t] = the first i in [0, n] with sorted[i] >= keys[t]
# (n if there is none) -- exactly what the reference C loop computes.
#
# Strategy: 4 independent binary searches run in lock step inside one YMM
# register (4 keys per 32 byte group).  The four sorted[mid] values are fetched
# with a single AVX2 vpgatherqq.  The remaining q & 3 keys are handled by a
# scalar tail loop doing the identical binary search in general registers.
#
# AT&T operand order for VSIB gathers reverses the Intel list
#   VPGATHERQQ ymm1(dst), vm64y, ymm2(mask)
# so it is written as
#   vpgatherqq <mask>, (<base>,<index>,8), <dst>
#
# No callee-saved registers are used, no other function is called.
# Only SSE2 / AVX / AVX2 instructions are used (no AVX-512).
#

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# ---- setup ------------------------------------------------------
	movq	%rdx, %r9		# r9 = q
	andq	$3, %r9			# r9 = q & 3  (number of tail keys)
	shrq	$2, %rdx		# rdx = q >> 2 (number of 4-key groups)

	movq	$1, %rax		# ymm12 = {1,1,1,1}   (for mid + 1)
	vmovq	%rax, %xmm12
	vpbroadcastq	%xmm12, %ymm12

	vmovq	%rdi, %xmm13		# ymm13 = {n,n,n,n}   (initial hi)
	vpbroadcastq	%xmm13, %ymm13

	testq	%rdx, %rdx
	jz	.Ltail			# q < 4 -> only the scalar tail runs

	# ---- vector part: one iteration per 4 keys ------------------------
.Lgroup:
	vmovdqu	(%rcx), %ymm0		# ymm0 = keys[t..t+3]
	vpxor	%ymm1, %ymm1, %ymm1	# lo = 0
	vmovdqa	%ymm13, %ymm2		# hi = n

.Linner:
	vpcmpgtq	%ymm1, %ymm2, %ymm6	# active = (hi > lo)  per lane
	vmovmskpd	%ymm6, %eax
	testl	%eax, %eax
	jz	.Linner_done		# all four lanes converged -> lo == hi

	vpsubq	%ymm1, %ymm2, %ymm3	# delta = hi - lo  (non-negative)
	vpsrlq	$1, %ymm3, %ymm4	# half = delta / 2
	vpaddq	%ymm4, %ymm1, %ymm3	# mid = lo + (hi-lo)/2     (<= hi-1)
	vpaddq	%ymm12, %ymm3, %ymm5	# mid + 1

	vmovdqa	%ymm6, %ymm7		# gather mask (gather zeroes it)
	vpgatherqq	%ymm7, (%rsi,%ymm3,8), %ymm8	# ymm8 = sorted[mid]
					# masked lanes do not touch memory

	vpcmpgtq	%ymm8, %ymm0, %ymm9	# hit = (key > sorted[mid])
	vpand	%ymm9, %ymm6, %ymm10	# sel = hit & active

					# ymm11 = ~sel
	vpcmpeqq	%ymm10, %ymm10, %ymm11
	vpxor	%ymm10, %ymm11, %ymm11

					# hi = sel ? hi : mid
	vpand	%ymm2, %ymm10, %ymm14	#   sel & hi
	vpand	%ymm3, %ymm11, %ymm3	#   ~sel & mid
	vpor	%ymm3, %ymm14, %ymm2

					# lo = sel ? mid+1 : lo
	vpand	%ymm5, %ymm10, %ymm15	#   sel & (mid+1)
	vpand	%ymm1, %ymm11, %ymm3	#   ~sel & lo
	vpor	%ymm3, %ymm15, %ymm1

	jmp	.Linner

.Linner_done:
	vmovdqu	%ymm1, (%r8)		# store the 4 lower bounds (lo == hi)
	addq	$32, %rcx		# keys += 4
	addq	$32, %r8		# idx  += 4
	decq	%rdx
	jnz	.Lgroup

	# ---- scalar tail: 0..3 leftover keys -----------------------------
.Ltail:
	testq	%r9, %r9
	jz	.Ldone

.Ltail_loop:
	movq	(%rcx), %rdx		# key = keys[t]
	addq	$8, %rcx
	xorl	%r10d, %r10d		# lo = 0
	movq	%rdi, %r11		# hi = n

.Ltail_search:
	movq	%r11, %rax
	subq	%r10, %rax
	shrq	$1, %rax
	addq	%r10, %rax		# mid = lo + (hi - lo)/2   (never overflows)
	cmpq	%rdx, (%rsi,%rax,8)	# flags: sorted[mid] - key  (signed)
	cmovge	%rax, %r11		# sorted[mid] >= key  ->  hi = mid
	leaq	1(%rax), %rax		# mid + 1  (lea does not touch flags)
	cmovl	%rax, %r10		# sorted[mid] <  key  ->  lo = mid + 1
	cmpq	%r10, %r11
	jg	.Ltail_search		# while (lo < hi)

	movq	%r10, (%r8)		# idx[t] = lo
	addq	$8, %r8
	decq	%r9
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
