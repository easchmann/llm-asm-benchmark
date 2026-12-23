	.section .text
	.globl histogram
	.type histogram, @function
histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# System V x86-64 calling convention:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# We need to:
	# 1. Zero out hist[0..nbins-1]
	# 2. For each i in [0, n): hist[data[i]]++

	# Use callee-saved registers: %rbx, %rbp, %r12, %r13, %r14, %r15
	# We must save and restore these registers.

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %rbx      # rbx = n
	movq %rsi, %r12      # r12 = data
	movq %rdx, %r13      # r13 = nbins
	movq %rcx, %r14      # r14 = hist

	# Step 1: Zero out hist[0..nbins-1]
	movq $0, %r15        # counter for zeroing
	cmpq $0, %r13
	jle .zero_done

.zero_loop:
	movq $0, (%r14, %r15, 8)
	addq $1, %r15
	cmpq %r15, %r13
	jl .zero_loop

.zero_done:
	# Now do the histogram counting
	# for i = 0 to n-1: hist[data[i]]++
	
	cmpq $0, %rbx
	jle .done

	movq $0, %r15        # i = 0

.count_loop:
	# Load data[i]
	movq (%r12, %r15, 8), %rax   # rax = data[i]
	# rax is the bin index (0 to nbins-1)
	# Increment hist[data[i]]
	# hist + data[i]*8
	movq (%r14, %rax, 8), %rcx
	addq $1, %rcx
	movq %rcx, (%r14, %rax, 8)
	
	addq $1, %r15
	cmpq %r15, %rbx
	jl .count_loop

.done:
	# Restore callee-saved registers
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	ret
	.size histogram, .-histogram

	.section .note.GNU-stack, "", @progbits
