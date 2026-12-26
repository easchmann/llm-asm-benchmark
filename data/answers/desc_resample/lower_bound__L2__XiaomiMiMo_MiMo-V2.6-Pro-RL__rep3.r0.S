	.file	"lower_bound.s"
	.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 calling convention:
#   rdi = n      rsi = sorted      rdx = q
#   rcx = keys   r8  = idx
#
# Note on comparison semantics: the elements are signed `long`, so all
# orderings are signed (e.g. negative keys are handled correctly).
#
# For every key we run a classic bounds-correct lower_bound binary search:
#   lo = 0, hi = n
#   while (lo < hi) {
#       mid = (lo + hi) >> 1;                 // mid < n whenever lo < hi
#       if (sorted[mid] >= key) hi = mid; else lo = mid + 1;
#   }
#   idx[t] = lo;                              // in [0, n]
#
# The two conditional moves in the inner loop make the search free of
# unpredictable data-dependent branches.

	.globl	lower_bound
	.type	lower_bound, @function

	.p2align 4
lower_bound:
	leaq	(%rcx, %rdx, 8), %rcx		# rcx = keys + q (one past the end)

	.p2align 4
.Lkey_loop:
	movq	(%rdx), %r11			# r11 = keys[t]
	xorl	%eax, %eax			# lo = 0
	movq	%rdi, %r9			# hi = n

	.p2align 4
.Lsearch:
	leaq	(%rax, %r9), %r10
	shrq	%r10				# r10 = mid = (lo + hi) >> 1
	cmpq	%r11, (%rsi, %r10, 8)		# sorted[mid] ? key
	cmovge	%r10, %r9			# sorted[mid] >= key -> hi = mid
	leaq	1(%r10), %r10			# r10 = mid + 1 (does not touch flags)
	cmovl	%r10, %rax			# sorted[mid] <  key -> lo = mid + 1
	cmpq	%r9, %rax			# lo < hi ?
	jb	.Lsearch

	movq	%rax, (%r8)			# idx[t] = lo
	addq	$8, %rdx			# next key
	addq	$8, %r8				# next output slot
	cmpq	%rcx, %rdx
	jb	.Lkey_loop

	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack, "", @progbits
