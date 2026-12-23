	.text
	.globl histogram
	.type histogram, @function
histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	#
	# Step 1: Clear hist array (hist is undefined on entry)
	# Step 2: Count: for i in 0..n-1, hist[data[i]]++
	# Step 3: Return
	#
	# Use callee-saved registers where needed to avoid clobbering args.
	# We'll save rcx (hist) and rdx (nbins) if we use other registers.
	# Actually, let's just use rdi, rsi, rcx as they come in, and use
	# rax, rbx, rcx... wait, we need to preserve rdi, rsi, rdx, rcx?
	# No, the caller doesn't care about them after the call.
	# But we do need to be careful with our own use.
	#
	# Let's use:
	# rax = loop counter for clearing
	# rcx = hist pointer (keep it)
	# rdx = nbins (keep it for comparison)
	# rdi = n
	# rsi = data
	# rbx = index for counting loop (callee-saved, but we'll just use a general one)
	# Actually, let's just use rax for clearing, then repurpose.
	#
	# Clear hist:
	# We need to zero nbins elements.
	# Use rax as counter.

	# Save nothing; use caller-saved registers freely.
	# rdi=n, rsi=data, rdx=nbins, rcx=hist

	# Clear hist array
	movq	%rdx, %rax		# rax = nbins
clear_loop:
	movq	$0, (%rcx,%rax,8)	# hist[rax] = 0
	decq	%rax
	jnz	clear_loop

	# Count loop
	# We need to iterate over data[0..n-1]
	# Use rax as index (0 to n-1)
	# rdi = n
	movq	$0, %rax			# rax = 0
count_loop:
	cmpq	%rdi, %rax
	jge	count_done

	# r8 = data[rax]
	movq	(%rsi,%rax,8), %r8	# r8 = data[rax]

	# hist[r8]++
	# rcx is hist, r8 is the index
	lock incq	(%rcx,%r8,8)	# hist[r8]++

	incq	%rax
	jmp	count_loop

count_done:
	ret

	.size histogram, .-histogram
