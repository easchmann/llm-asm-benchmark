	.text
	.globl lower_bound
	.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key, computes the index of the first element of sorted that is
# >= key (or n if none), using a branchless binary search.
#
# Invariant: the answer lies in [b, b+len]. Each step probes sorted[b+half-1]
# with half = len/2. If that value < key, the answer is at least b+half, so
# b advances. The length then shrinks to len-half. When len reaches 1, the
# answer is b + (sorted[b] < key).

lower_bound:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	mov	%rdi, %rbx		# rbx = n (kept across keys)
	test	%rdx, %rdx
	jz	.Ldone

.Lkey:
	mov	(%rcx), %r9		# r9  = key
	xor	%r10d, %r10d		# r10 = b (base index) = 0
	mov	%rbx, %r11		# r11 = len = n
	cmp	$1, %r11
	jbe	.Lfinal

.Lloop:
	mov	%r11, %rax
	shr	$1, %rax		# rax = half = len / 2
	lea	-1(%r10,%rax), %r12	# r12 = b + half - 1
	mov	(%rsi,%r12,8), %r13	# r13 = sorted[b + half - 1]
	lea	(%r10,%rax), %r14	# r14 = b + half
	cmp	%r9, %r13		# flags from r13 - r9
	cmovl	%r14, %r10		# if sorted[...] < key: b = b + half
	sub	%rax, %r11		# len -= half
	cmp	$1, %r11
	ja	.Lloop

.Lfinal:
	mov	(%rsi,%r10,8), %r13	# r13 = sorted[b]
	cmp	%r9, %r13
	setl	%al			# al = (sorted[b] < key)
	movzbq	%al, %rax
	add	%r10, %rax		# result = b + (sorted[b] < key)
	mov	%rax, (%r8)

	add	$8, %rcx
	add	$8, %r8
	dec	%rdx
	jnz	.Lkey

.Ldone:
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
