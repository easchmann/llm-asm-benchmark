	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
	# No prologue, no callee-saved registers, no calls.

	# ---------------------------------------------------------------
	# Phase A: zero all nbins qwords of hist (hist is out-only).
	# ---------------------------------------------------------------
	vpxor	%ymm0, %ymm0, %ymm0	# zero vector (ymm0; xmm0 is its low half)
	shlq	$3, %rdx		# rdx = 8*nbins = byte length of hist
	movq	%rcx, %r8		# r8 = running store pointer (hist base kept in rcx)
	movq	%rdx, %r9		# r9 = remaining bytes to store

	# main loop: 32 bytes (4 qwords) per iteration, tested BEFORE the store
.Lzero32:
	cmpq	$32, %r9
	jb	.Lzero128
	vmovdqu	%ymm0, (%r8)		# unaligned store, any alignment is fine
	addq	$32, %r8
	subq	$32, %r9
	jmp	.Lzero32

	# tail: 16 bytes (2 qwords), at most once
.Lzero128:
	cmpq	$16, %r9
	jb	.Lzero64
	vmovdqu	%xmm0, (%r8)		# VEX-encoded 128-bit store
	addq	$16, %r8
	subq	$16, %r9

	# tail: 8 bytes (1 qword), at most once; leftover is always a multiple of 8
.Lzero64:
	cmpq	$8, %r9
	jb	.Lzeroed
	movq	$0, (%r8)

.Lzeroed:
	# ---------------------------------------------------------------
	# Phase B: hist[data[i]]++ for i = 0 .. n-1 (scalar; there is no
	# scatter below AVX-512, so this cannot be vectorized).
	# ---------------------------------------------------------------
	leaq	(%rsi,%rdi,8), %r10	# end = data + 8*n
	testq	%rdi, %rdi
	jle	.Ldone			# safety net for n <= 0 (spec says n >= 1)

.Lcount:
	movq	(%rsi), %rax		# bin index, guaranteed in [0, nbins-1]
	addq	$1, (%rcx,%rax,8)	# hist[bin]++   (scale 8 = sizeof(long))
	addq	$8, %rsi
	cmpq	%r10, %rsi
	jne	.Lcount			# exactly n iterations (n is exact)

.Ldone:
	vzeroupper			# avoid AVX -> SSE transition penalty for caller
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
