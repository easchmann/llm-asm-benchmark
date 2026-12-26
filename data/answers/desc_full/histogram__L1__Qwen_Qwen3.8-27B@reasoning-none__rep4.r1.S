	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# SysV x86-64 calling convention:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist

histogram:
	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	# r12 = n
	movq	%rsi, %r13	# r13 = data
	movq	%rdx, %r14	# r14 = nbins
	movq	%rcx, %r15	# r15 = hist

	# Step 1: Zero out hist array (nbins * 8 bytes)
	cmpq	$0, %r14
	je	.Lcheck_n

	movq	%r15, %rdi	# destination pointer
	movq	%r14, %rcx	# count (number of 8-byte elements)
	movq	$0, %rax		# value to store
	rep	stosq
	# After rep stosq: rdi = hist + 8*nbins, rcx = 0

.Lcheck_n:
	# Step 2: If n == 0, we're done
	cmpq	$0, %r12
	je	.Ldone

	# Main loop: for each element in data, increment hist[data[i]]
	# r13 = data pointer
	# r12 = remaining count
	# r15 = hist base

.Lloop:
	movq	(%r13), %rax		# rax = data[i]
	addq	$8, %r13		# advance data pointer
	decq	%r12			# decrement counter
	leaq	(%r15, %rax, 8), %rdi	# rdi = &hist[data[i]]
	lock addq $1, (%rdi)		# hist[data[i]]++
	jne	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size histogram, .-histogram
