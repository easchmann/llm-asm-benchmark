/* call-id: 961522 */
/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in [0, q):
 *     idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 *
 * Since `sorted` is non-decreasing, this equals the number of elements of
 * `sorted` that are strictly smaller than keys[t].  It is found with one
 * branchless (cmov-based) binary search per query: O(q*log n) time, no
 * data-dependent branches, no calls, no out-of-bounds accesses.
 *
 * GNU as, AT&T syntax, x86-64 System V (Linux):
 *   rdi = n   rsi = sorted   rdx = q   rcx = keys   r8 = idx
 */

	.text
	.p2align	4

	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx			# %rbx is callee-saved
	movq	%rdx, %rbx		# %rbx = number of queries left

.Louter:				# ---- one iteration per query ----
	movq	(%rcx), %r9		# %r9 = key = keys[t]
	addq	$8, %rcx		# keys++

	movq	%rsi, %r10		# %r10 = base pointer = &sorted[base_idx]
	movq	%rdi, %r11		# %r11 = len = n
	# Invariant: base_idx <= answer <= base_idx + len <= n
	# (all reads below stay inside sorted[0 .. n-1])

.Linner:				# ---- branchless binary search ----
	movq	%r11, %rax
	shrq	$1, %rax		# %rax = half = len/2 (>= 1 since len >= 2)
	leaq	(%r10,%rax,8), %rdx	# %rdx = &sorted[base_idx + half]
	cmpq	%r9, -8(%rdx)		# compare sorted[base_idx + half - 1] with key (signed)
	cmovl	%rdx, %r10		# if sorted[base_idx+half-1] < key:  base += half
	subq	%rax, %r11		# len -= half  (len becomes ceil(len/2))
	cmpq	$1, %r11
	ja	.Linner			# repeat while len > 1; len == 1 on exit

	# len == 1 -> the answer is base_idx or base_idx + 1
	cmpq	%r9, (%r10)		# compare sorted[base_idx] with key (signed)
	leaq	8(%r10), %rdx		# candidate pointer for base_idx + 1
	cmovl	%rdx, %r10		# if sorted[base_idx] < key: answer = base_idx + 1

	subq	%rsi, %r10		# convert pointer back to an element index
	shrq	$3, %r10
	movq	%r10, (%r8)		# idx[t] = result
	addq	$8, %r8			# idx++

	decq	%rbx
	jne	.Louter			# next query

	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
