	.text
	.globl popcount
	.type popcount, @function
	.section .note.GNU-stack,"",@progbits

# void popcount(long n, const unsigned long *a, long *counts)
# System V ABI:
#   %rdi = n
#   %rsi = a
#   %rdx = counts

popcount:
	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved registers we might use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12     # r12 = n
	movq	%rsi, %r13     # r13 = a
	movq	%rdx, %r14     # r14 = counts

	testq	%r12, %r12
	jle	L_done

	movq	$0, %r11        # r11 = i (loop counter)

L_loop:
	movq	(%r13, %r11, 8), %rax
	movq	%rax, %rbx

	# Popcount algorithm (bit twiddling) for 64-bit:
	# Count bits in pairs, then nibbles, then bytes, then sum all bytes.

	# Step 1: count bits in adjacent pairs
	shrq	$1, %rbx
	andq	$0x5555555555555555, %rbx
	subq	%rbx, %rax

	# Step 2: count bits in groups of 4
	movq	%rax, %rbx
	shrq	$2, %rbx
	andq	$0x3333333333333333, %rbx
	andq	$0x3333333333333333, %rax
	addq	%rbx, %rax

	# Step 3: count bits in groups of 8
	movq	%rax, %rbx
	shrq	$4, %rbx
	addq	%rbx, %rax
	andq	$0x0F0F0F0F0F0F0F0F, %rax

	# Step 4: sum all 8 bytes using multiply by 0x0101010101010101
	movq	$0x0101010101010101, %rbx
	mulq	%rbx
	shrq	$56, %rax

	movq	%rax, (%r14, %r11, 8)

	addq	$1, %r11
	cmpq	%r12, %r11
	jl	L_loop

L_done:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size popcount, .-popcount
