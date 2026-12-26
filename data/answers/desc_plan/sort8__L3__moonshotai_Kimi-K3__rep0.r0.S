# sort8.S — void sort8(long n, long *a)
#
# In-place ascending sort of each consecutive group of 8 int64 elements.
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Leaf function: no calls of any kind, no SIMD (GPR + CMOV only).
#
# Args:   rdi = n (positive multiple of 8), rsi = a (in/out)
#
# Method: each 64-byte group is loaded into r8..r15, sorted with a
#         19-comparator Batcher odd-even mergesort network (branchless
#         CMP + 2x CMOVG per comparator, depth 6), and stored back.
#         The leftover (n & 7) elements — always 0 under the stated
#         contract — are handled by a scalar insertion sort so that any
#         n >= 0 stays safe and in bounds.
#
# Register roles:
#   rdi        n, then outer-loop index i in the tail
#   rsi        p, running pointer to current group (+64 per iteration)
#   rdx        end_main = a + 8*(n & -8), one past last complete group
#   rcx        k = n & 7 (tail length)
#   rax        compare-and-swap temp / tail temp
#   r8..r15    elements e0..e7 of the current group
#   r9, r10    tail temps
#   r12..r15   callee-saved: pushed in prologue, popped in single epilogue

	.text
	.globl	sort8
	.type	sort8, @function

# Order the pair (lo, hi) ascending, signed 64-bit, branch-free.
# Clobbers rax; reads flags from cmp only — CMOV does not clobber flags,
# so one CMP feeds both CMOVGs. Signed CMOVG covers the full int64 range.
.macro CSWAP lo, hi
	movq	\lo, %rax		# temp = lo
	cmpq	\hi, \lo		# flags from lo - hi
	cmovgq	\hi, \lo		# if lo > hi: lo = min
	cmovgq	%rax, \hi		# if lo > hi: hi = max
.endm

sort8:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdx = end_main = a + 8 * (n & -8)
	movq	%rdi, %rdx
	andq	$-8, %rdx
	leaq	(%rsi,%rdx,8), %rdx

	# rcx = k = n & 7 (tail length, 0 under the contract)
	movq	%rdi, %rcx
	andq	$7, %rcx

	# rsi = p; guard: skip main loop if no complete group (n < 8)
	cmpq	%rdx, %rsi
	jae	.Ltail

	.p2align 4
.Lloop:
	# ---- load group: e0..e7 -> r8..r15 ----
	movq	0(%rsi),  %r8
	movq	8(%rsi),  %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %r11
	movq	32(%rsi), %r12
	movq	40(%rsi), %r13
	movq	48(%rsi), %r14
	movq	56(%rsi), %r15

	# ---- Batcher odd-even mergesort network: 19 comparators ----
	# Layer 1
	CSWAP	%r8,  %r9
	CSWAP	%r10, %r11
	CSWAP	%r12, %r13
	CSWAP	%r14, %r15
	# Layer 2
	CSWAP	%r8,  %r10
	CSWAP	%r9,  %r11
	CSWAP	%r12, %r14
	CSWAP	%r13, %r15
	# Layer 3
	CSWAP	%r9,  %r10
	CSWAP	%r13, %r14
	# Layer 4
	CSWAP	%r8,  %r12
	CSWAP	%r9,  %r13
	CSWAP	%r10, %r14
	CSWAP	%r11, %r15
	# Layer 5
	CSWAP	%r10, %r12
	CSWAP	%r11, %r13
	# Layer 6
	CSWAP	%r9,  %r10
	CSWAP	%r11, %r12
	CSWAP	%r13, %r14

	# ---- store sorted group back (all stores after all loads) ----
	movq	%r8,  0(%rsi)
	movq	%r9,  8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%r12, 32(%rsi)
	movq	%r13, 40(%rsi)
	movq	%r14, 48(%rsi)
	movq	%r15, 56(%rsi)

	# next group; loop while p < end_main
	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lloop

.Ltail:
	# p == end_main here: insertion sort of k = n & 7 leftover elements.
	# Under the contract k == 0, so this costs exactly one compare.
	cmpq	$1, %rcx
	jbe	.Lepi			# k == 0 or k == 1: already sorted

	movq	$1, %rdi		# i = 1
.Louter:
	movq	%rdi, %r10		# j = i
.Linner:
	# while (j > 0 && a[j-1] > a[j]): swap(a[j-1], a[j]); j--
	movq	-8(%rsi,%r10,8), %rax	# a[j-1]
	movq	0(%rsi,%r10,8),  %r9	# a[j]
	cmpq	%r9, %rax		# a[j-1] - a[j]
	jle	.Linner_done		# a[j-1] <= a[j]: stop inner loop
	movq	%rax, 0(%rsi,%r10,8)
	movq	%r9,  -8(%rsi,%r10,8)
	decq	%r10
	jnz	.Linner
.Linner_done:
	incq	%rdi
	cmpq	%rcx, %rdi
	jb	.Louter

.Lepi:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
