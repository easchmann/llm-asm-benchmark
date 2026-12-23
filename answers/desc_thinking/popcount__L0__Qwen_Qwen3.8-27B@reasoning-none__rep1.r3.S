	.text
	.globl popcount
	.type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# %rdi = n
# %rsi = a
# %rdx = counts

popcount:
	# Save callee-saved registers we will use
	push %rbx
	push %r12
	push %r13
	push %r14

	# %r12 = n (loop counter)
	mov %rdi, %r12

	# %r13 = a (input pointer)
	mov %rsi, %r13

	# %r14 = counts (output pointer)
	mov %rdx, %r14

.L_outer:
	cmp $0, %r12
	je .L_end

	# Load current element
	mov (%r13), %rax

	# Count set bits using POPCNT (SSE4.2, widely available)
	# Fallback: if POPCNT not available, we'd need a different approach,
	# but modern x86-64 systems support it. For broader compatibility,
	# we could use a bit manipulation approach, but POPCNT is faster.
	# Let's use POPCNT for performance.
	popcnt %rax, %rax

	# Store result
	mov %rax, (%r14)

	# Advance pointers
	add $8, %r13
	add $8, %r14

	# Decrement counter
	dec %r12

	jmp .L_outer

.L_end:
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size popcount, .-popcount
