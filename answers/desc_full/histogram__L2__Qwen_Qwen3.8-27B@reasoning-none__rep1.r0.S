	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save callee-saved registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# r12 = data
	# r13 = hist
	# r14 = n
	# r15 = nbins
	mov %rsi, %r12
	mov %rcx, %r13
	mov %rdi, %r14
	mov %rdx, %r15

	# We need to zero out hist first.
	# Use a loop to zero hist.
	# hist is nbins longs.
	
	# Zero out hist using a loop with AVX or just scalar.
	# Let's use a simple loop to zero hist.
	
	# Zero hist: for i in 0..nbins-1, hist[i] = 0
	mov $0, %rax
	cmp %r15, %rax
	je .Ldone_zero
.Lzero_loop:
	movq $0, (%r13,%rax,8)
	inc %rax
	cmp %r15, %rax
	jne .Lzero_loop
.Ldone_zero:

	# Now iterate over data and count
	# r12 = data pointer
	# r13 = hist pointer
	# r14 = n
	# r15 = nbins

	mov $0, %rax   # index i
	cmp %r14, %rax
	je .Ldone

.Lcount_loop:
	movq (%r12,%rax,8), %rbx   # data[i]
	# hist[data[i]]++
	# hist is at r13, each element 8 bytes
	movq (%r13,%rbx,8), %rcx
	inc %rcx
	movq %rcx, (%r13,%rbx,8)
	inc %rax
	cmp %r14, %rax
	jne .Lcount_loop

.Ldone:
	# Restore registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size histogram, .-histogram
