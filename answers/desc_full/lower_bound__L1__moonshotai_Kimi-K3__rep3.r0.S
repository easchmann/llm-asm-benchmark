	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%r12

	movq	%rdi, %r12		# r12 = n
	testq	%rdx, %rdx
	jz	.Ldone

	# rsi = sorted base
	# rdx = remaining query count
	# rcx = keys cursor
	# r8  = idx cursor
.Lquery_loop:
	movq	(%rcx), %r9		# r9 = key
	xorl	%r11d, %r11d		# lo = 0
	movq	%r12, %rdi		# len = n

	# Invariant: answer is lo + (number of remaining elements < key
	# in sorted[lo .. lo+len)).
.Lsearch_loop:
	testq	%rdi, %rdi
	jz	.Lstore

	movq	%rdi, %rax
	shrq	$1, %rax		# half = len >> 1
	leaq	(%r11,%rax), %r10	# mid = lo + half

	xorl	%ebx, %ebx
	cmpq	%r9, (%rsi,%r10,8)
	setl	%bl			# cond = (sorted[mid] < key), signed

	incq	%r10			# candidate lo = mid + 1

	testq	%rbx, %rbx
	cmovne	%r10, %r11		# lo = cond ? mid + 1 : lo

	movq	%rdi, %r10
	subq	%rax, %r10
	decq	%r10			# candidate len = len - half - 1

	testq	%rbx, %rbx
	cmovne	%r10, %rax		# rax = cond ? len - half - 1 : half
	movq	%rax, %rdi		# len = rax
	jmp	.Lsearch_loop

.Lstore:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lquery_loop

.Ldone:
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
