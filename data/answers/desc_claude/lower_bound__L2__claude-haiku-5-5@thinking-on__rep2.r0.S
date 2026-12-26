	.text
	.globl lower_bound
	.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key t, computes the smallest i in [0, n] such that
# i == n or sorted[i] >= keys[t], using a branchless binary search.
#
# Register use:
#   r13 = n (saved copy)        r10 = t (key index)
#   r11 = current key           rbx = base index
#   r9  = len                   rdi = half
#   r12 = candidate index       rax = scratch

lower_bound:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdi, %r13			# r13 = n
	xor	%r10d, %r10d			# t = 0

.Louter:
	cmp	%rdx, %r10			# t < q ?
	jge	.Ldone

	mov	(%rcx,%r10,8), %r11		# key = keys[t]
	xor	%ebx, %ebx			# base = 0
	mov	%r13, %r9			# len = n

	# Invariant: base + len <= n, and the answer lies in [base, base+len].
	# Loop while len > 1: probe sorted[base + len/2] and shrink the window.
.Lloop:
	cmp	$1, %r9
	jbe	.Lfinal

	mov	%r9, %rdi
	shr	$1, %rdi			# half = len / 2
	lea	(%rbx,%rdi), %r12		# cand = base + half
	mov	(%rsi,%r12,8), %rax		# rax = sorted[cand]
	cmp	%rax, %r11			# flags from key - sorted[cand]
	cmovg	%r12, %rbx			# if sorted[cand] < key: base = cand
	sub	%rdi, %r9			# len -= half
	jmp	.Lloop

	# len == 1: answer is base + (sorted[base] < key)
.Lfinal:
	mov	(%rsi,%rbx,8), %rax		# rax = sorted[base]
	cmp	%rax, %r11			# flags from key - sorted[base]
	setg	%al				# al = (sorted[base] < key)
	movzbq	%al, %rax
	add	%rbx, %rax			# result = base + (sorted[base] < key)
	mov	%rax, (%r8,%r10,8)		# idx[t] = result

	inc	%r10
	jmp	.Louter

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
