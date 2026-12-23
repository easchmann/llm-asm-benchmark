	.text
	.p2align	4
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n        (>= 1)
#   rsi = data     (n int64 values, each in [0, nbins-1])
#   rdx = nbins    (>= 1)
#   rcx = hist     (nbins int64 outputs, undefined on entry)
#
# Uses only caller-saved registers: no prologue, no stack, no calls.
histogram:
	# ----------------------------------------------------------------
	# Phase 1: zero hist[0 .. nbins)
	# ----------------------------------------------------------------
	movq	%rdx, %r8
	shrq	$2, %r8			# r8 = nbins / 4 (vector iterations)
	movq	%rdx, %r9
	andq	$3, %r9			# r9 = nbins % 4 (scalar tail count)
	xorl	%eax, %eax		# rax = element index into hist
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = four zero int64 lanes

	testq	%r8, %r8
	je	.Lzero_tail
	.p2align	4
.Lzero_loop:
	vmovdqu	%ymm0, (%rcx,%rax,8)	# hist[rax .. rax+3] = 0
	addq	$4, %rax
	decq	%r8
	jne	.Lzero_loop

.Lzero_tail:
	testq	%r9, %r9
	je	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%rcx,%rax,8)	# hist[rax] = 0
	addq	$1, %rax
	decq	%r9
	jne	.Lzero_tail_loop
.Lzero_done:

	# ----------------------------------------------------------------
	# Phase 2: count occurrences, hist[data[i]]++ for i in [0, n)
	# (data values are guaranteed in range, so no masking/clamping)
	# ----------------------------------------------------------------
	movq	%rdi, %r8
	shrq	$2, %r8			# r8 = n / 4 (unrolled block count)
	movq	%rdi, %r9
	andq	$3, %r9			# r9 = n % 4 (tail count)
	xorl	%eax, %eax		# rax = element index i into data
	# n and nbins are dead now: rdi and rdx become scratch registers

	testq	%r8, %r8
	je	.Lcount_tail
	.p2align	4
.Lcount_loop:
	movq	(%rsi,%rax,8), %r10	# data[i+0]
	movq	8(%rsi,%rax,8), %r11	# data[i+1]
	movq	16(%rsi,%rax,8), %rdi	# data[i+2]
	movq	24(%rsi,%rax,8), %rdx	# data[i+3]
	# Four read-modify-write increments.  Same-address RMWs retain
	# program order on x86, so repeated bins are still counted exactly.
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)
	incq	(%rcx,%rdi,8)
	incq	(%rcx,%rdx,8)
	addq	$4, %rax
	decq	%r8
	jne	.Lcount_loop

.Lcount_tail:
	testq	%r9, %r9
	je	.Ldone
.Lcount_tail_loop:
	movq	(%rsi,%rax,8), %rdx	# data[i]
	incq	(%rcx,%rdx,8)		# hist[data[i]]++
	addq	$1, %rax
	decq	%r9
	jne	.Lcount_tail_loop

.Ldone:
	vzeroupper			# leave no dirty upper-ymm state
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
