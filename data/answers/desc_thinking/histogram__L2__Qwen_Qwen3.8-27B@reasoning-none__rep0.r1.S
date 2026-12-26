	.section .text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# System V calling convention:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save callee-saved registers we'll use
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp

	# Save arguments in callee-saved registers
	mov %rdi, %r12		# r12 = n
	mov %rsi, %r13		# r13 = data
	mov %rdx, %r14		# r14 = nbins
	mov %rcx, %r15		# r15 = hist

	# Zero out histogram: nbins longs
	mov %r15, %rbx		# rbx = hist pointer
	mov %r14, %rcx		# rcx = nbins (loop counter)

.Lzero_loop:
	test %rcx, %rcx
	jle .Lzero_done
	movq $0, (%rbx)
	add $8, %rbx
	dec %rcx
	jmp .Lzero_loop

.Lzero_done:

	# Now iterate through data and build histogram
	# r13 = data, r12 = n, r15 = hist

	mov %r13, %rbx		# rbx = pointer to current data element
	mov %r12, %rcx		# rcx = n (loop counter)

.Lcount_loop:
	test %rcx, %rcx
	jle .Ldone

	# Load data value
	movq (%rbx), %rax		# rax = data[i]
	add $8, %rbx			# advance data pointer

	# hist[rax] += 1
	movq (%r15,%rax,8), %rdx
	inc %rdx
	movq %rdx, (%r15,%rax,8)

	dec %rcx
	jmp .Lcount_loop

.Ldone:
	# Restore callee-saved registers
	leave
	ret

	.size histogram, .-histogram
