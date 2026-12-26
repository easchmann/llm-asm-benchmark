# histogram(long n, const long *data, long nbins, long *hist)
# SysV ABI: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
#
# Plan:
#   - Partition [0, nbins) into "psizei" chunks of "chunk" bins.
#   - For each chunk, sweep the whole data array and count only values
#     whose bin falls inside the current chunk ("range filtering").
#   - Counting is done with scalar adds (values are indices).
#   - Adjacent small chunks are merged up to a maximum length so the
#     number of passes stays bounded & the filter stays efficient.

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		# r8 = n
	movq	%rsi, %r9		# r9 = data
	movq	%rdx, %r10		# r10 = nbins
	movq	%rcx, %r11		# r11 = hist

	# ---- reset hist: for b in [0,nbins): hist[b] = 0 -----------------
	movq	%rcx, %rdi
	xorq	%rax, %rax
	movq	%r10, %rcx
	cld
	rep	stosq			# hist cleared

	# ---- decide chunk size -------------------------------------------
	# target: at most MAXP passes, but chunk covers at least a few bins
	#   chunk = (nbins + MAXP-1) / MAXP , MAXP = 20
	movq	%r10, %rax
	addq	$19, %rax
	xorq	%rdx, %rdx
	movq	$20, %rcx
	divq	%rcx			# rax = ceil(nbins/20)
	movq	%rax, %r12		# r12 = chunk size

	# ---- outer loop over chunks --------------------------------------
	xorq	%r13, %r13		# r13 = base (first bin of chunk)
.chunk_loop:
	cmpq	%r13, %r10
	jle	.done

	movq	%r13, %rax
	addq	%r12, %rax
	cmpq	%rax, %r10
	cmovlq	%r10, %rax		# rax = min(base+chunk, nbins) = hi
	movq	%rax, %r14		# r14 = hi
	subq	%r13, %rax		# rax = len
	movq	%rax, %r15		# r15 = len

	# ---- sweep data -------------------------------------------------
	movq	%r9, %rdi		# rdi = data pointer
	movq	%r8, %rdx		# rdx = remaining count
	testq	%rdx, %rdx
	jle	.next_chunk

	movq	%r13, %rsi		# rsi = base
	movq	%r14, %rax		# rax = hi

.per_chunk_sweep:
	movq	(%rdi), %rcx
	addq	$8, %rdi

	# fast reject: v < base  ||  v >= hi   ->  unsigned (v - base) >= len
	movq	%rcx, %rbx
	subq	%rsi, %rbx
	cmpq	%r15, %rbx
	jae	.skip			# outside chunk

	# hist[base + (v - base)]++  ==  hist[v]++
	leaq	(%r11, %rcx, 8), %rbp
	incq	(%rbp)

.skip:
	decq	%rdx
	jnz	.per_chunk_sweep

.next_chunk:
	movq	%r14, %r13
	jmp	.chunk_loop

.done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	retq
