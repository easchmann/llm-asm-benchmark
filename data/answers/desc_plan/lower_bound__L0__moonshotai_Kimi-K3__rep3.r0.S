# lower_bound — x86-64, System V AMD64, GNU as (AT&T syntax)
#
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
#   rdi = n          (live, never modified; hi reloaded from it per key)
#   rsi = sorted     (live, never modified)
#   rdx = q          (outer loop bound)
#   rcx = keys       (live, never modified)
#   r8  = idx        (live, never modified)
#
# Working registers:
#   r9  = t          (outer loop counter)
#   r10 = key        (keys[t], loaded once per key; arrays do not overlap)
#   rax = lo         (also the value stored to idx[t])
#   r11 = hi
#   rbx = mid        (callee-saved: the one register we must preserve)
#
# Scalar GPR-only implementation; no SSE/AVX state is touched, so no
# vzeroupper is needed.  No calls, no stack locals, no red-zone use.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx			# save the only callee-saved register used

	xorl	%r9d, %r9d		# t = 0 (32-bit op zero-extends to 64)
	cmpq	%rdx, %r9
	jge	.Ldone			# defensive pre-test: exit if t >= q
					# (contract says q >= 1; this also covers q <= 0)

.Louter:
	movq	(%rcx,%r9,8), %r10	# key = keys[t]
	xorl	%eax, %eax		# lo = 0
	movq	%rdi, %r11		# hi = n

	# Inner loop: while (lo < hi) { ... }
	# Invariants: 0 <= lo <= hi <= n, and mid satisfies lo <= mid < hi,
	# so the interval strictly shrinks and the loop always terminates.
.Linner:
	cmpq	%rax, %r11		# flags from hi - lo
	jle	.Lstore			# hi <= lo  =>  loop finished

	movq	%r11, %rbx
	subq	%rax, %rbx		# rbx = hi - lo  (strictly positive here)
	shrq	$1, %rbx		# logical shift = /2 for positive value
	addq	%rax, %rbx		# rbx = mid = lo + (hi - lo)/2
					# (overflow-safe unlike (lo + hi)/2)

	cmpq	%r10, (%rsi,%rbx,8)	# flags from sorted[mid] - key
	jl	.Lraise			# sorted[mid] < key  =>  lo = mid + 1

	movq	%rbx, %r11		# else sorted[mid] >= key: hi = mid
	jmp	.Linner			# equality lands here: yields leftmost lb

.Lraise:
	leaq	1(%rbx), %rax		# lo = mid + 1
	jmp	.Linner

.Lstore:
	movq	%rax, (%r8,%r9,8)	# idx[t] = lo (final lo == hi == lower bound)
	incq	%r9			# t++
	cmpq	%rdx, %r9
	jl	.Louter			# while (t < q), signed

.Ldone:
	popq	%rbx			# restore callee-saved register
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
