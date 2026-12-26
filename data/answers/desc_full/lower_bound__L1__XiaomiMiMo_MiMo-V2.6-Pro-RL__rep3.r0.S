	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# System V AMD64 ABI arguments:
	#   %rdi = n        (number of elements in sorted)
	#   %rsi = sorted
	#   %rdx = q
	#   %rcx = keys
	#   %r8  = idx      (output)
	#
	# Per query: branchless binary search over the window [lo, lo+len)
	# of sorted.  Invariant during the search:
	#     sorted[i] <  key   for i <  lo
	#     sorted[i] >= key   for i >= lo + len
	# The window always shrinks, so the loop terminates with len == 0
	# and lo == index of the first element >= key (possibly n).

	pushq	%r12
	pushq	%r13

	testq	%rdx, %rdx		# q == 0: nothing to do
	je	.Ldone

	.p2align	4
.Lquery:
	movq	(%rcx), %r9		# key = keys[t]
	addq	$8, %rcx
	xorl	%r12d, %r12d		# lo  = 0
	movq	%rdi, %r13		# len = n

	testq	%r13, %r13		# keep n == 0 well defined
	je	.Lstore

	.p2align	4
.Lsearch:
	leaq	-1(%r13), %r10		# candidate len if key >  sorted[mid]
	shrq	$1, %r10		#   (len - 1) >> 1
	movq	%r13, %rax
	shrq	$1, %rax		# half = len >> 1, candidate if key <= sorted[mid]
	leaq	(%r12,%rax), %r11	# mid = lo + half
	cmpq	(%rsi,%r11,8), %r9	# (signed) key - sorted[mid]; flags only
	leaq	1(%r11), %r11		# mid + 1
	cmovg	%r11, %r12		# key >  sorted[mid]: lo  = mid + 1
	cmovg	%r10, %r13		#                    len = (len - 1) >> 1
	cmovle	%rax, %r13		# key <= sorted[mid]: len = len >> 1
	testq	%r13, %r13
	jne	.Lsearch

.Lstore:
	movq	%r12, (%r8)		# idx[t] = lo
	addq	$8, %r8
	decq	%rdx
	jne	.Lquery

.Ldone:
	popq	%r13
	popq	%r12
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
