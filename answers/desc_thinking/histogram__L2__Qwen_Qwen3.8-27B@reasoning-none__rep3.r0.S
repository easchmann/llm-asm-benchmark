	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Arguments (System V ABI, x86-64):
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist
	#
	# Need to zero out hist[0..nbins-1], then for each data[i], hist[data[i]]++
	#
	# Strategy:
	# 1. Zero hist using memset-like loop (or rep stosq)
	# 2. Loop over data, incrementing hist[data[i]]

	# Save callee-saved registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp

	# %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist

	# Save arguments in callee-saved regs for reuse
	mov %rdi, %r12   # r12 = n
	mov %rsi, %r13   # r13 = data
	mov %rdx, %r14   # r14 = nbins
	mov %rcx, %r15   # r15 = hist

	# Zero out hist[0..nbins-1]
	# Use rep stosq for fast zeroing
	mov %r14, %rcx       # count = nbins
	xor %eax, %eax
	mov %r15, %rdi
	rep stosq

	# Now iterate over data
	# %r13 = data pointer
	# %r15 = hist pointer
	# %r12 = n (count)

	test %r12, %r12
	jz .Ldone

	mov $0, %rbx        # index into data, 0
.Lloop:
	mov (%r13,%rbx,8), %rax   # rax = data[index]
	# rax is between 0 and nbins-1
	mov (%r15,%rax,8), %rcx    # rcx = hist[data[index]]
	inc %rcx
	mov %rcx, (%r15,%rax,8)    # hist[data[index]] = rcx
	inc %rbx
	cmp %rbx, %r12
	jne .Lloop

.Ldone:
	# Return; %rax is whatever, but we don't need to set anything
	# Restore saved registers
	pop %rbp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size histogram, .-histogram
	.section .note.GNU-stack,"",@progbits
