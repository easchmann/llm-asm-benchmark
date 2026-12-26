	.text
	.globl histogram
	.type histogram, @function
histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	#
	# Plan:
	# 1. Clear hist array: for b in 0..nbins-1, hist[b] = 0
	# 2. Count: for i in 0..n-1, hist[data[i]]++
	# 3. Return
	#
	# Only caller-saved registers are used.

	# Step 1: Clear hist array
	# We need to set hist[0..nbins-1] = 0
	# Use rax as loop counter for bins
	movq	%rdx, %rax		# rax = nbins (number of bins)

clear_loop:
	movq	$0, (%rcx,%rax,8)	# hist[rax] = 0
	decq	%rax
	jnz	clear_loop

	# Step 2: Count occurrences
	# rax will be the index into data (0 to n-1)
	movq	%rdi, %rax		# rax = n (number of data elements)
	# We'll count down from n-1 to 0, or up from 0 to n-1
	# Let's use a counter that goes from 0 to n-1
	movq	$0, %r8			# r8 = index into data
	movq	%rdi, %r9			# r9 = n (for comparison)

count_loop:
	# Check if r8 >= r9 (n)
	cmpq	%r9, %r8
	jge	count_done

	# Load data[r8]
	movq	(%rsi,%r8,8), %r10	# r10 = data[r8]

	# Increment hist[r10]
	# hist + 8*r10
	incq	(%rcx,%r10,8)		# hist[r10]++

	# Next iteration
	incq	%r8
	jmp	count_loop

count_done:
	ret

	.size histogram, .-histogram
