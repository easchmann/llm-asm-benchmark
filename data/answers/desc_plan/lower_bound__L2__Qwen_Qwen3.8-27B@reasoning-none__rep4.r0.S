	.section .text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V calling convention:
	# %rdi = n
	# %rsi = sorted (pointer)
	# %rdx = q
	# %rcx = keys (pointer)
	# %r8  = idx (pointer)

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# Outer loop: process each key in keys[0..q-1]
	# %rdx = q (remaining count)
	# %rcx = keys pointer
	# %r8  = idx pointer
	# %rsi = sorted pointer (base)
	# %rdi = n

	# Check if q == 0
	cmpq $0, %rdx
	je 1f

outer_loop:
	# Load the key value
	movq (%rcx), %r14   # val = keys[t]

	# Binary search setup
	# low = 0
	# high = n
	movq $0, %r15       # low = 0
	movq %rdi, %r12     # high = n

	# Binary search loop: while (low < high)
bs_loop:
	# Check if low >= high
	cmpq %r12, %r15
	jge bs_done

	# mid = low + (high - low) / 2
	# To avoid overflow: mid = low + ((high - low) >> 1)
	movq %r12, %r13     # r13 = high
	subq %r15, %r13     # r13 = high - low
	shrq $1, %r13       # r13 = (high - low) / 2
	addq %r15, %r13     # r13 = low + (high - low) / 2 = mid

	# ptr = sorted + mid * 8
	# lea (%rsi, %r13, 8), %r11
	lea (%rsi, %r13, 8), %r11

	# Load sorted[mid]
	movq (%r11), %r10   # r10 = sorted[mid]

	# Compare sorted[mid] with val
	# if sorted[mid] >= val: high = mid
	# else: low = mid + 1
	cmpq %r14, %r10     # compare sorted[mid] (r10) with val (r14)
	jge bs_ge

	# sorted[mid] < val, so low = mid + 1
	movq %r13, %r15     # low = mid
	incl %r15           # low = mid + 1
	jmp bs_loop

bs_ge:
	# sorted[mid] >= val, so high = mid
	movq %r13, %r12     # high = mid
	jmp bs_loop

bs_done:
	# Result is in %r15 (low == high)
	# Store result into idx[t]
	movq %r15, (%r8)

	# Increment pointers for next key
	addq $8, %rcx       # keys pointer += 8
	addq $8, %r8        # idx pointer += 8

	# Decrement q
	decq %rdx
	jne outer_loop

1:
	# Epilogue: restore callee-saved registers
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
