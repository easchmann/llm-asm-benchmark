	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# arg1: rdi = n
	# arg2: rsi = data
	# arg3: rdx = nbins
	# arg4: rcx = hist

	# Save callee-saved registers we will use
	pushq %rbp
	movq %rsp, %rbp

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# r12 = n
	movq %rdi, %r12
	# r13 = data
	movq %rsi, %r13
	# r14 = nbins
	movq %rdx, %r14
	# r15 = hist
	movq %rcx, %r15

	# Zero-initialize hist array: hist[0..nbins-1] = 0
	# Use rep stosq to zero out nbins * 8 bytes
	movq %r15, %rdi      # destination = hist
	movq %r14, %rcx      # count = nbins (in qwords)
	xorl %eax, %eax
	rep stosq

	# Now process data: for i in 0..n-1, hist[data[i]]++
	# Simple scalar loop

	movq %r12, %rax        # rax = n (counter)
	movq %r13, %rsi        # rsi = data pointer
	movq %r15, %rdx        # rdx = hist pointer

	# Check if n is 0 or negative
	testq %rax, %rax
	jle .Ldone

.Lloop:
	# Load data value
	movq (%rsi), %rcx       # rcx = data[i]

	# Increment hist[rcx]
	leaq (%rdx,%rcx,8), %r8  # r8 = &hist[rcx]
	movq (%r8), %r9           # r9 = hist[rcx]
	addq $1, %r9
	movq %r9, (%r8)

	# Advance
	addq $8, %rsi
	decq %rax
	jnz .Lloop

.Ldone:
	# Restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size histogram, .-histogram
