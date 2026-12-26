	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = sorted (pointer)
	# %rdx = q
	# %rcx = keys (pointer)
	# %r8  = idx (pointer)

	# Save callee-saved registers we will use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# We'll use:
	# %r12 = n
	# %r13 = sorted
	# %r14 = keys (current key pointer)
	# %r15 = idx (current idx pointer)
	# %rbx = q (remaining queries)
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %rbx
	movq	%rcx, %r14
	movq	%r8,  %r15

	# Loop over queries: while rbx > 0
.Lquery_loop:
	cmpq	$0, %rbx
	je	.Ldone

	# Load the current query key
	movq	(%r14), %r11
	movq	%r11, %rax		# rax holds the key value for binary search

	# Binary search in sorted[0..n)
	# We want smallest i in [0, n] such that sorted[i] >= key
	# If key > all elements, answer is n.
	# lo = 0, hi = n
	movq	$0, %rcx		# lo
	movq	%r12, %rdx		# hi

.Lbs_loop:
	# while lo < hi
	cmpq	%rdx, %rcx
	jae	.Lbs_done

	# mid = lo + (hi - lo) / 2
	movq	%rdx, %r9
	subq	%rcx, %r9
	shrq	%r9
	addq	%rcx, %r9		# r9 = mid

	# Compare sorted[mid] with key
	# Address = r13 + mid * 8
	leaq	(, %r9, 8), %r10
	addq	%r13, %r10
	cmpq	%rax, (%r10)

	# If sorted[mid] >= key, then hi = mid
	# Else lo = mid + 1
	jae	.Lbs_go_left
.Lbs_go_right:
	addq	$1, %r9
	movq	%r9, %rcx		# lo = mid + 1
	jmp	.Lbs_loop

.Lbs_go_left:
	movq	%r9, %rdx		# hi = mid
	jmp	.Lbs_loop

.Lbs_done:
	# rcx is the answer (lo)
	movq	%rcx, (%r15)

	# Advance pointers to next query
	leaq	8(%r14), %r14
	leaq	8(%r15), %r15
	decq	%rbx
	jmp	.Lquery_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size lower_bound, .-lower_bound
