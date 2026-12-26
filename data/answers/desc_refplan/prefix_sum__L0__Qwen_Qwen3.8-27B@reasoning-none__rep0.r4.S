	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# System V AMD64 ABI
	# %rdi: n
	# %rsi: a
	# %rdx: out

	movq  $0, %rax        # Initialize sum to 0
	movq  %rdi, %rcx      # Use rcx as loop counter

.loop:
	testq %rcx, %rcx     # Check if counter is 0
	je    .done

	# Load current element from array a
	movq  (%rsi), %r8

	# Add to running sum
	addq  %r8, %rax

	# Store running sum to output array
	movq  %rax, (%rdx)

	# Advance pointers to next element
	# 'long' is 8 bytes
	leaq  8(%rsi), %rsi
	leaq  8(%rdx), %rdx

	# Decrement counter
	decq  %rcx
	jmp   .loop

.done:
	ret
