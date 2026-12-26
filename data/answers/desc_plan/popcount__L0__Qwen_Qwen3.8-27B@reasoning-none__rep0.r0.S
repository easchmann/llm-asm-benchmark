	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Arguments (System V AMD64 ABI):
	#   rdi = n
	#   rsi = a
	#   rdx = counts
	#
	# Save n in r11 as remaining elements counter.
	movq	%rdi, %r11

	# Main loop: process 2 elements at a time while r11 >= 2
.Lmain_loop:
	cmpq	$2, %r11
	jl	.Lmain_loop_done

	# Load two 64-bit values from a
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx

	# Popcount each
	popcnt %rax, %rax
	popcnt %rcx, %rcx

	# Store results to counts
	movq	%rax, (%rdx)
	movq	%rcx, 8(%rdx)

	# Advance pointers
	addq	$16, %rsi
	addq	$16, %rdx

	# Decrement remaining count
	subq	$2, %r11

	jmp	.Lmain_loop

.Lmain_loop_done:
	# Handle remainder if r11 == 1
	cmpq	$1, %r11
	je	.Lremainder_done

	# Load and popcount single element
	movq	(%rsi), %rax
	popcnt %rax, %rax
	movq	%rax, (%rdx)

.Lremainder_done:
	ret
	.size popcount, .-popcount
