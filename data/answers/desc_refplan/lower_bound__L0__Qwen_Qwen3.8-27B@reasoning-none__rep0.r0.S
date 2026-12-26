	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movl	$0, %ecx		# temp: reset? no, rcx is keys
	# Actually we need to preserve rcx as keys. Let me re-plan.
	# We'll use:
	#   rdi = n
	#   rsi = sorted
	#   rdx = q (remaining count)
	#   rcx = keys (advancing)
	#   r8 = idx (advancing)
	#   r10 = current key
	#   r11 = lo
	#   rax = hi
	#   r9 = mid

	# Loop over keys
.loop_keys:
	cmpq	$0, %rdx
	jle	.Ldone

	movq	(%rcx), %r10	# r10 = keys[t]
	movq	$0, %r11		# lo = 0
	movq	%rdi, %rax		# hi = n

	# Binary search
.bsearch:
	cmpq	%rax, %r11		# lo >= hi?
	jge	.Lstore_idx		# if lo >= hi, done with this key

	# mid = lo + (hi - lo) / 2
	subq	%r11, %rax		# rax = hi - lo
	shrq	$1, %rax		# rax = (hi - lo) / 2
	addq	%r11, %rax		# rax = lo + (hi - lo)/2 = mid
	movq	%rax, %r9		# r9 = mid

	# Load sorted[mid]
	leaq	(0, %r9, 8), %r11	# r11 = &sorted[mid] offset... wait, need sorted + 8*mid
	movq	(%rsi,%r9,8), %r11	# r11 = sorted[mid]

	# Compare sorted[mid] < key (r10)
	cmpq	%r10, %r11		# compare r11 (sorted[mid]) with r10 (key)
	jl	.Lgo_lo		# if sorted[mid] < key, go lo = mid+1

	# else hi = mid
	movq	%r9, %rax		# hi = mid
	jmp	.bsearch

.Lgo_lo:
	addq	$1, %r9		# lo = mid + 1
	movq	%r9, %r11		# lo = mid + 1
	jmp	.bsearch

.Lstore_idx:
	movq	%r11, (%r8)	# idx[t] = lo (r11 still holds lo from the loop exit)
	addq	$8, %rcx		# keys += 8
	addq	$8, %r8		# idx += 8
	decq	%rdx		# q--
	jmp	.loop_keys

.Ldone:
	ret

	.size lower_bound, .-lower_bound
