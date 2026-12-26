	.file	"lower_bound.S"

	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Per query:
#     lo = 0, hi = n
#     while (lo < hi) {
#         mid = lo + (hi - lo) / 2;
#         if (sorted[mid] < key) lo = mid + 1; else hi = mid;
#     }
#     idx[t] = lo;
#
# The binary search body is branchless (cmov only), so the only branch inside
# the search is the loop back-edge.  Queries are processed 3 at a time so that
# three independent load chains (random accesses into `sorted`) are in flight
# at once; the remaining q % 3 queries go through the scalar loop at the end.
#
# This implementation deliberately uses plain x86-64 instructions only (no
# SIMD), so it runs on every x86-64 CPU.  All state needed for the loops fits
# in caller-saved registers; %rbx and %r12-%r15 (callee saved) are saved and
# restored, no stack frame is created.
#
# Register map:
#   %rbx = n-1          (clamp constant for the gather index of a lane)
#   %rsi = sorted base
#   %rcx = keys cursor  (+24 per group of 3, +8 per scalar query)
#   %r8  = idx cursor   (same advance as %rcx)
#   %rdx = number of queries not yet processed
#   %rdi = inner loop countdown, k = bit length of n
#   %rax = scratch (mid), %r11 = scratch (sorted[mid] / mid+1)
#   lane 0: lo=%r12 hi=%r13   lane 1: lo=%r14 hi=%r15   lane 2: lo=%r9 hi=%r10

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	-1(%rdi), %rbx		# rbx = n-1 (n >= 1)

	cmpq	$3, %rdx
	jb	.Ltail			# q < 3 -> single query loop

.Lbatch:
	# ---- start of a group of three queries -------------------------
	leaq	1(%rbx), %rax		# rax = n
	bsrq	%rax, %rdi		# floor(log2 n), defined because n >= 1
	leal	1(%edi), %edi		# k = bit length of n  (1 <= k <= 64)

	xorl	%r12d, %r12d		# lane0 lo = 0
	movq	%rax, %r13		# lane0 hi = n
	xorl	%r14d, %r14d		# lane1 lo = 0
	movq	%rax, %r15		# lane1 hi = n
	xorl	%r9d, %r9d		# lane2 lo = 0
	movq	%rax, %r10		# lane2 hi = n

.Linner:
	### ---- lane 0 : key = (%rcx) ---------------------------------
	movq	%r13, %rax
	subq	%r12, %rax
	shrq	%rax
	addq	%r12, %rax		# mid = lo + (hi-lo)/2
	cmpq	%rax, %rbx
	cmovlq	%rbx, %rax		# mid = min(mid, n-1)  (keeps it in range)
	movq	(%rsi,%rax,8), %r11	# sorted[mid]
	cmpq	%r11, (%rcx)		# flags = key - sorted[mid]
	leaq	1(%rax), %r11		# mid+1 (lea does not touch flags)
	cmovgq	%r11, %r12		# sorted[mid] <  key -> lo = mid+1
	cmovleq	%rax, %r13		# sorted[mid] >= key -> hi = mid

	### ---- lane 1 : key = 8(%rcx) -------------------------------
	movq	%r15, %rax
	subq	%r14, %rax
	shrq	%rax
	addq	%r14, %rax
	cmpq	%rax, %rbx
	cmovlq	%rbx, %rax
	movq	(%rsi,%rax,8), %r11
	cmpq	%r11, 8(%rcx)
	leaq	1(%rax), %r11
	cmovgq	%r11, %r14
	cmovleq	%rax, %r15

	### ---- lane 2 : key = 16(%rcx) ------------------------------
	movq	%r10, %rax
	subq	%r9, %rax
	shrq	%rax
	addq	%r9, %rax
	cmpq	%rax, %rbx
	cmovlq	%rbx, %rax
	movq	(%rsi,%rax,8), %r11
	cmpq	%r11, 16(%rcx)
	leaq	1(%rax), %r11
	cmovgq	%r11, %r9
	cmovleq	%rax, %r10

	decq	%rdi			# k iterations is always enough:
	jnz	.Linner			# gap shrinks to <= floor(n/2^k) = 0

	movq	%r12, (%r8)		# store the three answers
	movq	%r14, 8(%r8)
	movq	%r9, 16(%r8)
	addq	$24, %rcx
	addq	$24, %r8
	subq	$3, %rdx
	cmpq	$3, %rdx
	jae	.Lbatch

.Ltail:
	testq	%rdx, %rdx
	jz	.Ldone

.Lquery:
	movq	(%rcx), %r11		# key
	xorl	%r12d, %r12d		# lo = 0
	leaq	1(%rbx), %r13		# hi = n

.Lql:
	movq	%r13, %rax
	subq	%r12, %rax		# gap = hi - lo
	je	.Lqstore		# gap == 0 -> converged
	shrq	%rax
	addq	%r12, %rax		# mid < hi, so mid is always in range
	cmpq	%r11, (%rsi,%rax,8)	# flags = sorted[mid] - key
	cmovgeq	%rax, %r13		# sorted[mid] >= key -> hi = mid
	leaq	1(%rax), %r10		# mid+1 (flags preserved)
	cmovlq	%r10, %r12		# sorted[mid] <  key -> lo = mid+1
	jmp	.Lql

.Lqstore:
	movq	%r12, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lquery

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
