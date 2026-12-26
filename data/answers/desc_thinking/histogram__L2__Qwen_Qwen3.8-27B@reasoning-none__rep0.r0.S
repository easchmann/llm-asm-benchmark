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
	# r8 = (unused, but caller-saved)
	# r9 = (unused, but caller-saved)
	
	# We need to zero out the histogram first, then count.
	# 
	# Strategy:
	# 1. Zero the histogram array (nbins longs)
	# 2. Iterate through data array (n elements), for each value v, increment hist[v]
	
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
	# Use vectorized memset if possible
	mov $0, %rax
	mov %r14, %rcx		# count = nbins
	imul $8, %rcx		# size in bytes
	mov %r15, %rdi		# dest
	mov $0, %rsi		# source (fill value)
	# We can't call memset, so we'll do it manually
	# Actually, let's just do a simple loop to zero hist
	
	# Zero hist[0..nbins-1]
	mov %r15, %rbx		# rbx = hist
	mov %r14, %rcx		# rcx = nbins (loop counter)
	mov $0, %rax
	
.Lzero_loop:
	movq $0, (%rbx)
	add $8, %rbx
	dec %rcx
	jne .Lzero_loop
	
	# Now iterate through data and build histogram
	# r13 = data, r12 = n, r15 = hist
	
	mov %r13, %rbx		# rbx = pointer to current data element
	mov %r12, %rcx		# rcx = n (loop counter)
	
.Lcount_loop:
	cmp $0, %rcx
	je .Ldone
	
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
