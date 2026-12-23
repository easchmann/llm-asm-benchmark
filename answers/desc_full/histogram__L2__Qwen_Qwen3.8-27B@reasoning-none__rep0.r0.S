	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp

	# Zero out the histogram array (nbins longs = nbins*8 bytes)
	# We need to memset hist to 0
	mov %rdx, %r12      # r12 = nbins
	mov %rcx, %r13      # r13 = hist pointer

	# Zero out hist
	# Use rep stosq or manual loop
	mov $0, %rax
	mov %r12, %rcx      # rcx = count for stos
	mov %r13, %rdi      # rdi = dest
	rep stosq
	# But wait, we need to save/restore original values
	# Actually let's just do it carefully

	# We saved r12=nbins, r13=hist
	# Now process data
	mov %rsi, %r14      # r14 = data pointer
	mov %rdi, %r15      # r15 = n

	# Check if n == 0
	test %r15, %r15
	jz .Ldone

	# We need to iterate over data and increment hist[data[i]]
	# Simple approach: loop through each element
	# For each data[i], do hist[data[i]]++
	# This is O(n) with random access to hist

	# We'll use a loop
	mov $0, %rax        # index counter

.Lloop:
	cmp %r15, %rax
	je .Ldone

	# Load data[i]
	mov (%r14, %rax, 8), %rbx   # rbx = data[i] = bin index

	# Increment hist[rbx]
	# hist is at r13, element rbx is at r13 + rbx*8
	lock incq (%r13, %rbx, 8)

	incq %rax
	jmp .Lloop

.Ldone:
	# Restore
	leave
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size histogram, .-histogram
