	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
	# No prologue / no callee-saved registers used.

	# ---------------------------------------------------------------
	# Phase A: zero all nbins qwords of hist (hist is out-only).
	# ---------------------------------------------------------------
	vpxor	%ymm0, %ymm0, %ymm0	# zero vector (ymm0, and xmm0 = 0 too)
	shlq	$3, %rdx		# rdx = 8*nbins = byte length of hist
	movq	%rcx, %r8		# r8 = running store pointer (hist base kept in rcx)
	movq	%rdx, %r9		# r9 = remaining bytes to store

	# main loop: 32 bytes (4 qwords) per iteration
	cmpq	$32, %r9
	jb	.Lzero128
.Lzero32:
	vmovdqu	%ymm0, (%r8)		# unaligned, any alignment is fine
	addq	$32, %r8
	subq	$32, %r9
	jae	.Lzero32		# flags come from subq: loop while r9 >= 32

	# tail: 16 bytes (2 qwords)
.Lzero128:
	cmpq	$16, %r9
	jb	.Lzero64
	vmovdqu	%xmm0, (%r8)		# VEX-encoded 128-bit store
	addq	$16, %r8
	subq	$16, %r9

	# tail: 8 bytes (1 qword); leftover is always a multiple of 8
.Lzero64:
	cmpq	$8, %r9
	jb	.Lzeroed
	movq	$0, (%r8)

.Lzeroed:
	# ---------------------------------------------------------------
	# Phase B: hist[data[i]]++ for i = 0 .. n-1  (scalar, no scatter
	# exists below AVX-512, so this loop is element-at-a-time).
	# ---------------------------------------------------------------
	leaq	(%rsi,%rdi,8), %r10	# end = data + 8*n
	testq	%rdi, %rdi
	jle	.Ldone			# safety for n <= 0 (spec says n >= 1)

.Lcount:
	movq	(%rsi), %rax		# bin index, guaranteed in [0, nbins-1]
	addq	$1, (%rcx,%rax,8)	# hist[bin]++   (scale 8 = sizeof(long))
	addq	$8, %rsi
	cmpq	%r10, %rsi
	jne	.Lcount			# exactly n iterations

.Ldone:
	vzeroupper			# no AVX -> SSE penalty in the caller
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
