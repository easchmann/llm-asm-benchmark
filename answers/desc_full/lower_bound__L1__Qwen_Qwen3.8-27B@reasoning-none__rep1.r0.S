	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments:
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
	# %r14 = keys
	# %r15 = idx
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

	# %r14 points to current key
	# Load the query value
	movq	(%r14), %r11
	movq	%r11, %rax		# rax will hold the key value

	# Binary search in sorted[0..n)
	# We want smallest i in 0..n such that sorted[i] >= key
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
	shrq	$r9
	addq	%rcx, %r9		# r9 = mid

	# compare sorted[mid] with key
	# sorted is at %r13, each element 8 bytes
	leaq	(, %r9, 8), %r10
	addq	%r13, %r10
	cmpq	%rax, (%r10)

	# if sorted[mid] >= key, then hi = mid
	# else lo = mid + 1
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
	# Store into idx[0]
	movq	%rcx, (%r15)

	# Advance pointers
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
