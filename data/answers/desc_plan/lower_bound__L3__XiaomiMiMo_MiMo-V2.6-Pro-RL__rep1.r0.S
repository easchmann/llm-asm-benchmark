# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Needs AVX2 (uses vpgatherqq, vpcmpgtq, vpbroadcastq).  No calls, no frame.
#
#   rdi = n            rsi = sorted
#   rdx = q            rcx = keys            r8 = idx
#
# Algorithm: binary search for the first element >= key, run on 4 keys
# at a time with AVX2 (masked gather of the pivot elements), then a small
# scalar loop for the remaining q % 4 keys.  Exact results, duplicates
# handled (only "hi" moves on val >= key).

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	# --- vector loop: batches of 4 keys ------------------------------
	cmpq	$4, %rdx
	jl	.Ltail_entry

	movl	$1, %eax
	vpbroadcastq	%rax, %ymm7		# ymm7 = 1,1,1,1  (mid+1 helper)

	.p2align 4
.Lvloop:
	vmovdqu	(%rcx), %ymm0			# 4 keys of the batch
	vpxor	%ymm1, %ymm1, %ymm1		# lo = 0 (all lanes)
	vpbroadcastq	%rdi, %ymm2		# hi = n (all lanes)

	.p2align 4
.Lbsearch:
	vpcmpgtq	%ymm1, %ymm2, %ymm5	# active = (hi > lo) per lane
	vptest	%ymm5, %ymm5			# any lane still searching?
	jz	.Lbsearch_done

	vpsubq	%ymm1, %ymm2, %ymm3		# hi - lo        (never negative)
	vpsrlq	$1, %ymm3, %ymm3		# (hi - lo) >> 1 (logical = arith.)
	vpaddq	%ymm1, %ymm3, %ymm3		# mid = lo + ((hi-lo)>>1)  < n on
						# active lanes, so the read is legal
	vpgatherqq	%ymm5, (%rsi, %ymm3, 8), %ymm4
					# ymm4 = sorted[mid]; mask ymm5 is
					# clobbered by the gather -> rebuilt below

	vpcmpgtq	%ymm1, %ymm2, %ymm5	# active = (hi > lo) again
	vpcmpgtq	%ymm4, %ymm0, %ymm6	# (key > val) <=> (val < key)
	vpand	%ymm5, %ymm6, %ymm6		# lt = (val < key) on active lanes,
						# 0 on converged lanes

	# lo = lt ? mid + 1 : lo
	vpaddq	%ymm3, %ymm7, %ymm8		# mid + 1
	vpand	%ymm6, %ymm8, %ymm8		# lt   & (mid+1)
	vpandn	%ymm1, %ymm6, %ymm9		# ~lt  & lo
	vpor	%ymm8, %ymm9, %ymm1		# new lo

	# hi = lt ? hi : mid      (for a converged lane lo == hi == mid,
	# so this keeps hi unchanged there as well)
	vpand	%ymm6, %ymm2, %ymm8		# lt   & hi
	vpandn	%ymm3, %ymm6, %ymm9		# ~lt  & mid
	vpor	%ymm8, %ymm9, %ymm2		# new hi

	jmp	.Lbsearch

.Lbsearch_done:
	vmovdqu	%ymm1, (%r8)			# 4 answers -> idx[]

	addq	$32, %rcx			# keys += 4
	addq	$32, %r8			# idx  += 4
	subq	$4, %rdx
	cmpq	$4, %rdx
	jge	.Lvloop

	# --- scalar tail: the remaining q % 4 keys ----------------------
	.p2align 4
.Ltail_entry:
	testq	%rdx, %rdx
	jz	.Ldone

	.p2align 4
.Ltail_loop:
	xorl	%r9d, %r9d			# lo = 0
	movq	%rdi, %r10			# hi = n

.Ltail_search:
	movq	(%rcx), %rax			# key
	cmpq	%r10, %r9			# lo - hi
	jge	.Ltail_store
	movq	%r10, %r11
	subq	%r9, %r11
	shrq	$1, %r11
	addq	%r9, %r11			# mid = lo + ((hi-lo) >> 1)
	cmpq	(%rsi, %r11, 8), %rax		# key - sorted[mid]
	leaq	1(%r11), %rax			# mid + 1 (lea leaves flags alone)
	cmovg	%rax, %r9			# key > val  (val < key) -> lo = mid+1
	cmovle	%r11, %r10			# key <= val (val >= key) -> hi = mid
	jmp	.Ltail_search

.Ltail_store:
	movq	%r9, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Ltail_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack, "", @progbits
