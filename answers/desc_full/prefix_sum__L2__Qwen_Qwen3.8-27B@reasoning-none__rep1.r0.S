	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# void prefix_sum(long n, const long *a, long *out)
	# System V ABI:
	#   %rdi = n
	#   %rsi = a (const long *)
	#   %rdx = out (long *)

	# Save callee-saved registers we'll use: %rbx, %r12, %r13, %r14, %r15
	# Also we use XMM registers.

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = a (input pointer)
	movq	%rdx, %r14		# r14 = out (output pointer)

	# Check if n == 0 (though spec says n >= 1, handle it gracefully)
	cmpq	$0, %r12
	je	.Ldone

	# We'll process elements one at a time, accumulating a running sum.
	# Simple approach: iterate through n elements, keep running sum in %rax.
	# For each i from 0 to n-1:
	#   a_val = a[i]
	#   running_sum += a_val
	#   out[i] = running_sum

	# Initialize
	# %rax = running_sum
	# %rcx = index i
	# %rdi = current a pointer (will advance)
	# %rsi = current out pointer (will advance)

	movq	$0, %rax		# running_sum = 0
	movq	$0, %rcx		# i = 0
	movq	%r13, %rdi		# p_a = a
	movq	%r14, %rsi		# p_out = out

.Lloop:
	# Load a[i]
	movq	(%rdi), %rbx
	# running_sum += a[i]
	addq	%rbx, %rax
	# Store running_sum to out[i]
	movq	%rax, (%rsi)
	# Advance pointers
	addq	$8, %rdi
	addq	$8, %rsi
	# i++
	addq	$1, %rcx
	# Compare
	cmpq	%r12, %rcx
	jl	.Lloop

.Ldone:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret

	.size prefix_sum, .-prefix_sum
