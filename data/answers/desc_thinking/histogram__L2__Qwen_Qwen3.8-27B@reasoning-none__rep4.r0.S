	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# First, zero out the histogram: hist[0..nbins-1] = 0
	movq	%rcx, %r12		# r12 = hist (save)
	movq	%rdx, %r13		# r13 = nbins (save)
	movq	%rsi, %r14		# r14 = data (save)
	movq	%rdi, %r15		# r15 = n (save)

	# Zero the histogram array
	cmpq	$0, %rdx
	je	.Ldone_zero

	movq	$0, %rax
	xorl	%eax, %eax
	movups	%xmm0, (%rcx)	# zero first 16 bytes (2 longs)
	shrq	%rdx, 1
	jb	.Lzero_done

.Lzero_loop:
	movups	%xmm0, (%rcx, 16)
	addq	$16, %rcx
	decq	%rdx
	jne	.Lzero_loop

.Lzero_done:
	# After zeroing, rcx points to the end. We need to restore hist for later.
	# Actually let's be more careful. Let's zero using a loop.

	# Let me redo this more carefully.
	# We'll zero hist[0..nbins-1]
	# Use a simple approach: loop and store zeros.

	# Actually, let me restart with a cleaner approach.

	# I'll restructure: first zero the histogram, then count.

	# But I already modified rcx and rdx above. Let me fix.

	# Actually, I need to re-zero properly. Let me write the whole thing cleanly.

	# Restart: we saved r12=hist, r13=nbins, r14=data, r15=n

	# Zero histogram: hist[0..nbins-1] = 0
	movq	%r12, %rcx		# rcx = hist
	movq	%r13, %rdx		# rdx = nbins

	cmpq	$0, %rdx
	je	.Lstart_count

	# Use SSE to zero in chunks of 16 bytes (2 longs)
	# Compute how many 16-byte chunks
	movq	%rdx, %rax
	shrq	%rax, 1		# rax = nbins / 2 (number of 16-byte chunks)
	movq	%r12, %rdi		# rdi = hist

	# Zero 16-byte chunks
	jmp	.Lzero_start

.Lzero_start:
	cmpq	$0, %rax
	je	.Lzero_tail

.Lzero_body:
	movups	%xmm0, (%rdi)
	addq	$16, %rdi
	decq	%rax
	jne	.Lzero_body

.Lzero_tail:
	# If nbins is odd, zero one more element
	movq	%r13, %rax
	andq	$1, %rax
	je	.Lstart_count
	movq	$0, (%rdi)

.Lstart_count:
	# Now count: for i in 0..n-1: hist[data[i]]++
	movq	%r14, %rsi		# rsi = data
	movq	%r15, %rcx		# rcx = n
	cmpq	$0, %rcx
	je	.Lend

.Lcount_loop:
	movq	(%rsi), %rax		# rax = data[i]
	addq	$8, %rsi
	# hist[data[i]]++
	movq	%r12, %rbx		# rbx = hist
	movq	(%rbx, %rax, 8), %rdx
	incq	%rdx
	movq	%rdx, (%rbx, %rax, 8)
	decq	%rcx
	jne	.Lcount_loop

.Lend:
	ret

	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
