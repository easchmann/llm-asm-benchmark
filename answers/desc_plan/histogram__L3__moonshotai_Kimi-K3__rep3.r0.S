	.text
	.globl	histogram
	.p2align	4
histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	movq	%rcx, %r8		# r8 = hist base (fixed; rcx will walk)
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = 0

	# Phase A: zero hist[0 .. nbins-1]
	jmp	.Lztest
.Lzloop:				# 4 longs (32 bytes) per iteration
	vmovdqu	%ymm0, (%rcx)
	addq	$32, %rcx
	subq	$4, %rdx
.Lztest:
	cmpq	$4, %rdx
	jae	.Lzloop

	cmpq	$2, %rdx		# one 128-bit step if >= 2 bins remain
	jb	.Lz1
	vmovdqu	%xmm0, (%rcx)
	addq	$16, %rcx
	subq	$2, %rdx

.Lz1:
	testq	%rdx, %rdx		# one scalar step if 1 bin remains
	jz	.Lcount
	movq	$0, (%rcx)

	# Phase B: count (n >= 1, so do-while is safe)
	.p2align	4
.Lcount:
	movq	(%rsi), %r9		# r9 = data[i]
	incq	(%r8,%r9,8)		# hist[data[i]] += 1
	addq	$8, %rsi
	subq	$1, %rdi
	jnz	.Lcount

	vzeroupper
	ret

	.section	.note.GNU-stack,"",@progbits
