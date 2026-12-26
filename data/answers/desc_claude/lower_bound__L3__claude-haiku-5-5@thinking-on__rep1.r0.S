	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# Arguments (System V):
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register use inside the loops:
#   rsi = sorted (constant)      rdi = n (constant)
#   rdx = queries remaining      rcx = current key pointer
#   r8  = current idx pointer    r9  = current key
#   rax = base pointer           r11 = len
#   r10 = half                   rbx = temporary address
#
# Branchless lower bound. Invariant: the answer lies in
# [base, base+len]. Each step halves len, and cmov selects the
# new base without a data-dependent branch.

lower_bound:
	pushq	%rbx

	testq	%rdx, %rdx
	jz	.Ldone			# q == 0: nothing to do

	testq	%rdi, %rdi
	jz	.Lzero			# n == 0: every answer is 0

.Lquery:
	movq	(%rcx), %r9		# key = keys[i]
	movq	%rsi, %rax		# base = sorted
	movq	%rdi, %r11		# len = n

.Lsearch:
	cmpq	$1, %r11
	jbe	.Ltail			# while len > 1

	movq	%r11, %r10
	shrq	$1, %r10		# half = len / 2
	leaq	(%rax,%r10,8), %rbx	# t = base + half (pointer)
	cmpq	(%rax,%r10,8), %r9	# flags from key - sorted[base+half]
	cmovgq	%rbx, %rax		# if sorted[base+half] < key: base = t
	subq	%r10, %r11		# len -= half
	jmp	.Lsearch

.Ltail:
	# len == 1: answer = base + (sorted[base] < key)
	xorl	%r10d, %r10d
	cmpq	(%rax), %r9		# flags from key - sorted[base]
	setgq	%r10b			# r10 = (sorted[base] < key)
	leaq	(%rax,%r10,8), %rax	# pointer to the answer element
	subq	%rsi, %rax
	shrq	$3, %rax		# convert byte offset to index

	movq	%rax, (%r8)		# idx[i] = answer
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lquery
	jmp	.Ldone

.Lzero:
	# n == 0: rdi is 0, so storing rdi stores the correct answer
	movq	%rdi, (%r8)
	addq	$8, %r8
	decq	%rdx
	jnz	.Lzero

.Ldone:
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
