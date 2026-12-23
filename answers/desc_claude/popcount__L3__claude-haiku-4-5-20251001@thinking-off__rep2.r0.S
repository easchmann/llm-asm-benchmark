.globl popcount
.text
popcount:
	# rdi = n (number of elements)
	# rsi = a (pointer to unsigned long array)
	# rdx = counts (pointer to long output array)
	
	# Handle edge case: n <= 0
	test	%rdi, %rdi
	jle	.done
	
	xor	%rax, %rax		# rax = loop counter (i = 0)
	
.loop:
	cmp	%rax, %rdi		# if i >= n, exit loop
	jle	.done
	
	# Load a[i]
	mov	(%rsi, %rax, 8), %rcx	# rcx = a[i]
	
	# Count set bits in rcx using built-in popcnt instruction
	popcnt	%rcx, %rcx		# rcx = popcount(a[i])
	
	# Store result in counts[i]
	mov	%rcx, (%rdx, %rax, 8)	# counts[i] = rcx
	
	# Increment counter and continue
	inc	%rax
	jmp	.loop
	
.done:
	ret
