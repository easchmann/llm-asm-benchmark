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
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# r12 = n
	mov %rdi, %r12
	# r13 = data
	mov %rsi, %r13
	# r14 = nbins
	mov %rdx, %r14
	# r15 = hist
	mov %rcx, %r15

	# Zero out the histogram array (nbins longs = nbins*8 bytes)
	# Use rep stosq: rax=0, rcx=nbins, rdi=hist
	mov $0, %rax
	mov %r14, %rcx
	mov %r15, %rdi
	rep stosq

	# Process data if n > 0
	test %r12, %r12
	jz .Ldone

	# Loop through data, for each element bin = data[i], hist[bin]++
	# r12 = remaining count (n)
	# r13 = data pointer
	# r15 = hist pointer

.Lloop:
	# Load data[0]
	mov (%r13), %rbx

	# Increment hist[rbx]
	lock incq (%r15, %rbx, 8)

	# Advance pointers and count
	dec %r12
	add $8, %r13
	jne .Lloop

.Ldone:
	# Restore registers and return
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size histogram, .-histogram
