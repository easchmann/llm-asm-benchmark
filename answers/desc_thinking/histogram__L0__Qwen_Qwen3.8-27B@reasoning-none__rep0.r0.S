	.text
	.globl histogram
	.type histogram, @function
histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist
	#
	# Save callee-saved registers we use
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rdi, %r12      # r12 = n
	movq    %rsi, %r13      # r13 = data
	movq    %rdx, %r14      # r14 = nbins
	movq    %rcx, %r15      # r15 = hist

	# Step 1: Zero out hist[0..nbins-1]
	# We'll zero 8 longs (64 bytes) at a time using SSE2
	# First, compute number of 64-byte blocks and remainder
	# nbins elements * 8 bytes each = nbins*8 bytes
	# We can zero in chunks of 8 elements (64 bytes) using xmm registers

	# Let's do it simply: loop over elements in chunks
	# Actually, let's zero in chunks of 8 longs using SSE2
	# We'll use a loop that zeroes 8 elements at a time

	# Zero hist in chunks of 8 longs (64 bytes)
	# Compute how many full groups of 8 we have
	movq    %r14, %rax
	shrq    %rax, 3         # rax = nbins / 8
	movq    %r15, %rbx      # rbx = hist pointer

	# Zero in chunks of 8 longs
	# Load a zero vector
	pxor    %xmm0, %xmm0

1:
	cmpq    $0, %rax
	je      2f
	movdqu  %xmm0, (%rbx)
	movdqu  %xmm0, 16(%rbx)
	movdqu  %xmm0, 32(%rbx)
	movdqu  %xmm0, 48(%rbx)
	addq    $64, %rbx
	decq    %rax
	jmp     1b

2:
	# Zero the remaining elements (nbins % 8)
	movq    %r14, %rax
	andq    $7, %rax        # rax = nbins % 8
	movq    $0, %rdx

3:
	cmpq    $0, %rax
	je      4f
	movq    %rdx, (%rbx)
	addq    $8, %rbx
	decq    %rax
	jmp     3b

4:
	# Now process data: for each element in data, increment hist[data[i]]
	# r13 = data, r12 = n, r15 = hist
	# We'll loop through data one element at a time
	# This is simple but not optimized for vectorization of the scatter
	movq    $0, %rax        # i = 0

5:
	cmpq    %r12, %rax
	jge     6f
	movq    (%r13,%rax,8), %rdx   # d = data[i]
	# hist[d]++
	movq    (%r15,%rdx,8), %rcx
	incq    %rcx
	movq    %rcx, (%r15,%rdx,8)
	incq    %rax
	jmp     5b

6:
	# Done
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret

	.size histogram, .-histogram
