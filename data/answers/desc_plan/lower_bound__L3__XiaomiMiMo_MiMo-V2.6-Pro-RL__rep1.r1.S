# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
#   rdi = n        rsi = sorted
#   rdx = q        rcx = keys        r8 = idx
#
# For each key we compute the first index i in [0, n] with sorted[i] >= key,
# (i = n if all elements are < key), by binary search.
#
# Only baseline x86-64 integer instructions are used (no VEX / AVX / AVX2):
# the running environment SIGILLs on AVX2 instructions (vpgatherqq etc.),
# so the implementation avoids all SIMD entirely.  Every load is an ordinary
# 8-byte scalar load, so no alignment or gathering assumptions are needed.
#
# Per heap invariant of the search: the answer lies in [lo, hi], and the loop
# stops with lo == hi == answer.  Comparisons are signed 64 bit (long values
# may be negative), and only "hi" moves on sorted[mid] >= key, so duplicates
# are resolved to the first occurrence.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align	4
lower_bound:
	pushq	%rbx			# callee-saved; holds mid + 1
	testq	%rdx, %rdx
	jle	.Lreturn		# q <= 0: nothing to do (q >= 1 by contract)

	.p2align	4
.Lnext_key:
	movq	(%rcx), %r10		# key = *keys
	xorl	%eax, %eax		# lo = 0
	movq	%rdi, %r9		# hi = n

	.p2align	4
.Lsearch:
	cmpq	%r9, %rax		# lo >= hi ?
	jge	.Lstore			# -> converged, answer = lo
	movq	%r9, %r11
	subq	%rax, %r11
	shrq	$1, %r11
	addq	%rax, %r11		# mid = lo + ((hi - lo) >> 1)   (never overflows)
	leaq	1(%r11), %rbx		# mid + 1
	cmpq	(%rsi,%r11,8), %r10	# flags for key - sorted[mid]
	cmovg	%rbx, %rax		# key >  sorted[mid]  (val < key) -> lo = mid + 1
	cmovle	%r11, %r9		# key <= sorted[mid]  (val >= key) -> hi = mid
	jmp	.Lsearch

.Lstore:
	movq	%rax, (%r8)		# *idx = lo
	addq	$8, %rcx		# keys += 1
	addq	$8, %r8			# idx  += 1
	decq	%rdx			# remaining keys
	jnz	.Lnext_key

.Lreturn:
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack, "", @progbits
