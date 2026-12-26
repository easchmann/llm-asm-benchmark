	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	.cfi_startproc
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# ---------------------------------------------------------
	# Part 1: Initialize hist to 0
	# ---------------------------------------------------------
	xor	%r8d, %r8d			# i = 0
	vpxor	%xmm0, %xmm0, %xmm0		# xmm0 = all zeros

init_scalar:
	cmp	%rdx, %r8
	jae	init_done

	movq	$0, (%rcx, %r8, 8)
	inc	%r8
	jmp	init_scalar

init_done:
	# ---------------------------------------------------------
	# Part 2: Histogram accumulation (scalar)
	# ---------------------------------------------------------
	xor	%r8d, %r8d			# i = 0

acc_scalar:
	cmp	%rdi, %r8
	jae	acc_done

	mov	(%rsi, %r8, 8), %rax		# rax = data[i]
	incq	(%rcx, %rax, 8)			# hist[data[i]]++
	inc	%r8
	jmp	acc_scalar

acc_done:
	ret

	.cfi_endproc

