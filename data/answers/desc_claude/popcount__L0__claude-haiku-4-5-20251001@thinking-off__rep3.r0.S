	.text
	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n (number of elements)
	# rsi = a (pointer to input array)
	# rdx = counts (pointer to output array)
	
	# Handle n <= 0 (though spec says n >= 1)
	test	%rdi, %rdi
	jle	.Lend
	
	xor	%rcx, %rcx		# rcx = loop counter (i)
	
.Lloop:
	# Load a[i] into rax
	mov	(%rsi, %rcx, 8), %rax
	
	# Count set bits using Brian Kernighan's algorithm
	xor	%r8, %r8		# r8 = count
	
.Lcount_loop:
	test	%rax, %rax
	jz	.Lcount_done
	
	# v &= v - 1
	mov	%rax, %r9
	sub	$1, %r9
	and	%r9, %rax
	
	# Increment count
	add	$1, %r8
	
	jmp	.Lcount_loop
	
.Lcount_done:
	# Store count in counts[i]
	mov	%r8, (%rdx, %rcx, 8)
	
	# Next iteration
	add	$1, %rcx
	cmp	%rcx, %rdi
	jne	.Lloop
	
.Lend:
	ret
