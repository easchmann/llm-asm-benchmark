	.text
	.globl	histogram
histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	# Clear the histogram array first. hist has nbins elements (8 bytes each).

	# Use r8 as index for clearing loop.
	xorl	%r8d, %r8d          # r8 = 0 (start index)
	testq	%rdx, %rdx
	jle	.count_start        # if nbins <= 0, skip clearing (should not happen)

clear_loop:
	# hist[r8] = 0
	movq	$0, (%rcx,%r8,8)
	incq	%r8
	cmpq	%rdx, %r8
	jl	clear_loop

.count_start:
	# Counting loop: for i = 0 to n-1, data[i] gives bin index, increment that counter.
	xorl	%eax, %eax          # r13 will be used as index, but we'll keep r8 free.
	# We'll use r11 as loop index since r8 was used for clearing (reuse r8 for counting loop)
	xorl	%r11d, %r11d        # r11 = 0 (i)

	testq	%rdi, %rdi
	jle	.done                # if n <= 0, nothing to do

count_loop:
	# Load data[i] into r9
	movq	(%rsi,%r11,8), %r9   # r9 = data[i]
	# Since r9 is guaranteed 0 <= r9 < nbins, just increment hist[r9]
	incq	(%rcx,%r9,8)
	incq	%r11
	cmpq	%rdi, %r11
	jl	count_loop

.done:
	ret
