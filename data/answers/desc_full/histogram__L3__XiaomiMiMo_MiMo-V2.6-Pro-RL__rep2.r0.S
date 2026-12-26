	.section	.text

	.globl	histogram
	.type	histogram, @function
	.p2align	4
histogram:
	# -----------------------------------------------------------------
	# System V AMD64 calling convention:
	#   rdi = n      number of elements in data
	#   rsi = data   input array  (n longs, values in [0, nbins-1])
	#   rdx = nbins  number of histogram bins
	#   rcx = hist   output array (nbins longs, output only)
	#
	# No stack frame, no calls, no callee-saved registers touched.
	#
	# Register usage:
	#   r8            elements of data still to be processed
	#   rsi           data read pointer
	#   rcx           hist base pointer
	#   rax,r9,r10,r11 values loaded from data / scratch
	# -----------------------------------------------------------------

	movq	%rdi, %r8		# r8 = n

	# -----------------------------------------------------------------
	# 1) hist[0 .. nbins-1] = 0      (vectorised memset, exact length)
	# -----------------------------------------------------------------
	movq	%rcx, %r10		# r10 = current store pointer
	movq	%rdx, %r9		# r9  = qwords still to clear
	vpxor	%xmm0, %xmm0, %xmm0

.Lclr_block:				# 4 * vmovdqu = 128 bytes per pass
	cmpq	$16, %r9
	jb	.Lclr_vec
	vmovdqu	%ymm0,   0(%r10)
	vmovdqu	%ymm0,  32(%r10)
	vmovdqu	%ymm0,  64(%r10)
	vmovdqu	%ymm0,  96(%r10)
	addq	$128, %r10
	subq	$16, %r9
	jmp	.Lclr_block

.Lclr_vec:				# 1 * vmovdqu = 32 bytes per pass
	cmpq	$4, %r9
	jb	.Lclr_small
	vmovdqu	%ymm0, (%r10)
	addq	$32, %r10
	subq	$4, %r9
	jmp	.Lclr_vec

.Lclr_small:				# at most 3 qwords remain
	testq	%r9, %r9
	jz	.Lcount
.Lclr_small_loop:
	movq	$0, (%r10)
	addq	$8, %r10
	decq	%r9
	jnz	.Lclr_small_loop

	# -----------------------------------------------------------------
	# 2) ++hist[data[i]]
	#    Four values per iteration: all four loads are issued first so
	#    that the four read-modify-writes can overlap (memory level
	#    parallelism).  Values are guaranteed in [0, nbins-1].
	# -----------------------------------------------------------------
.Lcount:
	testq	%r8, %r8
	jz	.Ldone
	cmpq	$4, %r8
	jb	.Ltail

	.p2align	4
.Lloop4:
	movq	  (%rsi), %rax
	movq	 8(%rsi), %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %r11
	addq	$32, %rsi

	addq	$1, (%rcx,%rax, 8)
	addq	$1, (%rcx,%r9,  8)
	addq	$1, (%rcx,%r10, 8)
	addq	$1, (%rcx,%r11, 8)

	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lloop4

	# ---- 0 .. 3 elements left ----
.Ltail:
	testq	%r8, %r8
	jz	.Ldone
.Ltail_loop:
	movq	(%rsi), %rax
	addq	$8, %rsi
	addq	$1, (%rcx,%rax, 8)
	decq	%r8
	jnz	.Ltail_loop

.Ldone:
	vzeroupper			# be kind to legacy-SSE callers
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
