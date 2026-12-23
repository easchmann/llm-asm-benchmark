# ---------------------------------------------------------------------------
# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key, compute the index of the first element of `sorted` that is
# >= the key, or n if there is no such element.
#
# Algorithm: branchless halving search, run in lockstep on 4 keys with AVX2.
# Conceptually the array is padded to a virtual length W = 2^(bsr(n)+1)
# (so n < W) with +infinity sentinels.  Exactly L = bsr(n)+1 halving
# steps are performed on a window [base, base+w), w starting at W, so every
# key performs the identical number of iterations with the identical half
# sequence -- which is what makes the SIMD lockstep legal.
#
# The +inf tail is emulated: the probe index p = base+half-1 is tested
# against n; out-of-range lanes are masked off in the gather (no memory
# access, no fault) and the gathered value is replaced by the sentinel
# INT64_MAX.  Since the comparison is the strict "value < key", the
# sentinel INT64_MAX compares exactly like +infinity against any key
# (INT64_MAX < key is always false), so the decisions match the virtual
# array exactly and no post-loop fixup is needed.
#
# Register allocation (System V entry: rdi=n, rsi=sorted, rdx=q, rcx=keys,
# r8=idx):
#   rbx = sorted base, rbp = n, r12 = keys cursor, r13 = idx cursor,
#   r14 = keys left, r15 = W (virtual window length, power of two),
#   r10 = live w inside the loops, rdi = INT64_MAX sentinel.
#
# Note on gather index width: vector-path indices travel as VSIB dwords,
# valid only because in-range probes satisfy p < n.  During the prologue
# n is checked against 2^31; larger n (which would need a >= 2^31 * 8 byte
# array) is routed entirely through the scalar path, which has full 64-bit
# indexing.
# ---------------------------------------------------------------------------

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Move arguments into their dedicated registers.
	mov	%rdi, %rbp			# n
	mov	%rsi, %rbx			# sorted
	mov	%r8,  %r13			# idx cursor
	mov	%rcx, %r12			# keys cursor
	mov	%rdx, %r14			# q (keys still to process)

	# W = 1 << (bsr(n) + 1);  n >= 1 is guaranteed, so bsr is defined.
	bsr	%rbp, %rdx
	inc	%rdx				# L = bsr(n) + 1, so W > n
	mov	$1, %r15
	mov	%edx, %ecx
	shl	%cl, %r15			# W = 2^L

	# ymm4 = broadcast of n (validity test: p < n)
	vmovq	%rbp, %xmm5
	vpbroadcastq %xmm5, %ymm4

	# ymm8 = broadcast of INT64_MAX sentinel
	movabs	$0x7fffffffffffffff, %rdi
	vmovq	%rdi, %xmm5
	vpbroadcastq %xmm5, %ymm8

	# If n >= 2^31 the dword VSIB indices of the vector path are unsafe;
	# process everything with the scalar path (full 64-bit indexing).
	mov	$0x80000000, %rax
	cmp	%rax, %rbp
	jae	.Louter

.Louter:					# process one block of 4 keys
	cmp	$4, %r14
	jb	.Ltail
	vmovdqu	(%r12), %ymm0			# the 4 keys
	vpxor	%xmm1, %xmm1, %xmm1		# per-lane base = 0
	mov	%r15, %r10			# w = W

.Linner:					# runs exactly L times
	mov	%r10, %r9
	shr	$1, %r9				# half = w >> 1
	lea	-1(%r9), %r11			# half - 1
	vmovq	%r11, %xmm5
	vpbroadcastq %xmm5, %ymm7		# ymm7 = half-1
	vmovq	%r9, %xmm5
	vpbroadcastq %xmm5, %ymm9		# ymm9 = half

	vpaddq	%ymm7, %ymm1, %ymm2		# p = base + (half-1), in [0, W-2]
	vpcmpgtq %ymm2, %ymm4, %ymm10		# valid = (n > p) per lane
	vmovdqa	%ymm8, %ymm3			# preload sentinel into gather dest
	# vpgatherqq: masked-off lanes keep the sentinel and do not touch
	# memory (avx2 gathers suppress faults for masked lanes).  Lane j
	# uses VSIB dword 2j = low 32 bits of p, correct whenever p < n.
	vpgatherqq %ymm10, (%rbx,%ymm2,8), %ymm3
	vpcmpgtq %ymm3, %ymm0, %ymm10		# ymm10 = advance mask, all-ones
						# per lane where (key > value),
						# i.e. value < key (strict)
	# Since the mask lanes are all-ones / all-zeros, blending base+half
	# in is equivalent to: base += (mask & half).
	vpand	%ymm9, %ymm10, %ymm11		# half on advancing lanes, else 0
	vpaddq	%ymm11, %ymm1, %ymm1		# base += that
	shr	$1, %r10
	cmp	$1, %r10
	ja	.Linner				# loop while w > 1

	vmovdqu	%ymm1, (%r13)			# store 4 results
	add	$32, %r12
	add	$32, %r13
	sub	$4, %r14
	jmp	.Louter

# ---------------------------------------------------------------------------
# Scalar tail: the last 1..3 keys (or everything when n >= 2^31).
# Identical L-iteration algorithm so edge behavior matches the vector path.
# ---------------------------------------------------------------------------
.Ltail:
	test	%r14, %r14
	jz	.Ldone
	mov	(%r12), %rax			# key
	mov	%r15, %r10			# w = W
	xor	%esi, %esi			# base = 0
.Ltinner:
	mov	%r10, %r9
	shr	$1, %r9				# half
	lea	-1(%r9), %rdx
	add	%rsi, %rdx			# p = base + half - 1
	cmp	%rbp, %rdx			# p vs n (signed)
	jge	.Ltinf				# p >= n -> virtual +inf
	mov	(%rbx,%rdx,8), %rcx		# v = sorted[p]
	jmp	.Ltcmp
.Ltinf:
	mov	%rdi, %rcx			# v = INT64_MAX sentinel
.Ltcmp:
	cmp	%rax, %rcx			# v vs key (signed)
	jge	.Ltno				# advance only if v < key
	add	%r9, %rsi			# base += half
.Ltno:
	shr	$1, %r10
	cmp	$1, %r10
	ja	.Ltinner
	mov	%rsi, (%r13)
	add	$8, %r12
	add	$8, %r13
	dec	%r14
	jnz	.Ltail

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
