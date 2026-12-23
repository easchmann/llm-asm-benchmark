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
	# Let's set up:
	#   %rbx = n
	#   %r12 = data
	#   %r13 = nbins
	#   %r14 = hist

	movq %rdi, %rbx      # rbx = n
	movq %rsi, %r12      # r12 = data
	movq %rdx, %r13      # r13 = nbins
	movq %rcx, %r14      # r14 = hist

	# Step 1: Zero out hist[0..nbins-1]
	# We'll zero it in chunks of 8 bytes (64-bit) or more efficiently.
	# Actually, let's zero it one element at a time since they're 64-bit longs,
	# but we can do multiple at once using SSE/AVX if beneficial.
	# However, for simplicity and correctness, let's zero each 64-bit element.
	# But we can optimize: zero out in chunks.

	# Let's zero nbins 64-bit elements.
	# We can use a loop with SSE2 to zero multiple at once (8 bytes each, so one qword per element).
	# Actually, since each element is 64 bits, we can zero one per store, or use 
	# a wider zero approach. Let's just do a simple loop.

	movq $0, %r15        # counter for zeroing
	cmpq $0, %r13
	jle .zero_done

.zero_loop:
	movq $0, (%r14)
	addq $8, %r14
	addq $1, %r15
	cmpq %r15, %r13
	jl .zero_loop

.zero_done:
	# Now %r14 points to hist + nbins*8, so we need to restore it
	# Actually, let's recalculate: hist was in %r14, and we advanced it.
	# Let's save the original hist pointer. Let me restructure.

	# Let me redo this more carefully.

	# I'll restructure: save original hist in a register we don't overwrite.
	# Let's use:
	#   %rbx = n
	#   %r12 = data
	#   %r13 = nbins  
	#   %r14 = hist (original)
	#   %r15 = temporary

	# Redo zeroing:
	movq $0, %r15
	cmpq $0, %r13
	jle .zeroing_done

.zeroing:
	movq $0, (%r14, %r15, 8)
	addq $1, %r15
	cmpq %r15, %r13
	jl .zeroing

.zeroing_done:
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
	ret
	.size histogram, .-histogram

	.section .note.GNU-stack, "", @progbits
