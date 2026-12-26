	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Parameters (System V AMD64 ABI):
	# rdi = n
	# rsi = sorted
	# rdx = q
	# rcx = keys
	# r8  = idx

	movq	%rdi, %r11		# save n
	movq	%rsi, %r12		# save sorted
	movq	%rdx, %r13		# save q
	movq	%rcx, %r14		# save keys
	movq	%r8,  %r15		# save idx

	# If q == 0, just return
	cmpq	$0, %r13
	jz	.Ldone

	movq	$0, %rax		# rax = i (loop counter for keys)

.Louter:
	cmpq	%r13, %rax
	je	.Ldone

	# Load key[i]
	movq	(%r14, %rax, 8), %rcx	# rcx = key

	# Binary search for lower_bound in sorted[0..n)
	movq	$0, %rdx			# lo = 0
	movq	%r11, %rsi			# hi = n

.Lsearch:
	# while (lo < hi)
	cmpq	%rsi, %rdx
	je	.Lfound

	movq	%rdx, %rax
	sarq	%rax, 1
	addq	%rsi, %rax
	sarq	%rax, 1
	# mid = (lo + hi) / 2
	# Better: mid = lo + (hi - lo) / 2
	subq	%rdx, %rsi
	sarq	%rsi, 1
	addq	%rdx, %rsi			# rsi = mid

	# Compare sorted[mid] with key
	movq	(%r12, %rsi, 8), %rax
	cmpq	%rcx, %rax			# compare sorted[mid] with key

	# if sorted[mid] < key, lo = mid + 1; else hi = mid
	jl	.Lgo_lo

	movq	%rsi, %rsi			# hi = mid
	jmp	.Lsearch

.Lgo_lo:
	addq	$1, %rsi
	movq	%rsi, %rdx			# lo = mid + 1
	jmp	.Lsearch

.Lfound:
	# lo is the lower_bound index
	movq	%rdx, %rsi			# rsi = result (lower_bound index)

	# Store into idx[i]
	movq	%rsi, (%r15, %rax, 8)

	# Increment i
	addq	$1, %rax
	jmp	.Louter

.Ldone:
	ret

	.size lower_bound, .-lower_bound
