	.file	"prefix_sum.s"
	.text
	.globl prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	# Save callee-saved registers we will use
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Set up pointers and counters
	# %rdi = n
	# %rsi = a
	# %rdx = out
	movq	%rdi, %r12		# r12 = original n
	movq	%rsi, %r13		# r13 = pointer to a
	movq	%rdx, %r14		# r14 = pointer to out

	# Initialize accumulator to zero
	vpxor	%ymm0, %ymm0, %ymm0

	# Calculate number of vector iterations (n / 4)
	movq	%r12, %rcx
	shrq	$2, %rcx			# rcx = n / 4

	# If n < 4, skip vector loop
	cmpq	$1, %rcx
	je	.Ltail_setup		# if n/4 == 1, we might have tail? No, if n=4, tail is 0. But jump to tail setup handles it. Actually just check if rcx > 0.
	jle	.Ltail_setup		# if n < 4, rcx will be 0

.Lvec_loop:
	vmovdqu	(%r13), %ymm1		# load 4 longs from a
	vaddq	%ymm1, %ymm0, %ymm0	# accumulate
	vmovdqu	%ymm0, (%r14)		# store 4 longs to out
	addq	$32, %r13			# advance a by 32 bytes
	addq	$32, %r14			# advance out by 32 bytes
	decq	%rcx
	jnz	.Lvec_loop

.Ltail_setup:
	# We need to extract the running sum from ymm0.
	# If the vector loop ran 0 times, ymm0 is all zeros.
	# The running sum is in the most significant 64-bit lane of ymm0 (lane 3).
	# If no vector loop ran, lane 3 is 0, which is correct.
	
	# Move lane 3 to lane 0
	vpermq	$0x03, %ymm0, %ymm1
	# Extract low 64 bits into r15
	vmovq	%ymm1, %r15

	# Calculate remainder
	movq	%r12, %rcx
	andq	$3, %rcx			# rcx = n % 4

	# If remainder is 0, we are done
	je	.Lepilogue

.Ltail_loop:
	movq	(%r13), %rbx		# load a[i]
	addq	%rbx, %r15		# r15 += a[i]
	movq	%r15, (%r14)		# out[i] = r15
	addq	$8, %r13			# advance a
	addq	$8, %r14			# advance out
	decq	%rcx
	jnz	.Ltail_loop

.Lepilogue:
	# Restore registers
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
