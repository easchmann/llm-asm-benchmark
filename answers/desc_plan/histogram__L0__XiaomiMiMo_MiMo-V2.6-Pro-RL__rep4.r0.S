# x86-64 implementation of
#   void histogram(long n, const long *data, long nbins, long *hist);
#
# SysV AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Only caller-saved registers are used, so no prologue/epilogue register
# saves are needed and %rsp is never touched.

	.text
	.globl	histogram
	.type	histogram, @function
histogram:

	# ---------------------------------------------------------------
	# Phase A: hist[b] = 0 for b = 0 .. nbins-1
	# ---------------------------------------------------------------
	vpxor	%ymm0, %ymm0, %ymm0		# ymm0 = 256-bit zero

	movq	%rdx, %r8
	shrq	$2, %r8				# r8 = qV = nbins / 4
	andl	$3, %edx			# edx = rV = nbins % 4
	movq	%rcx, %r9			# r9 = write cursor = hist

	testq	%r8, %r8
	jz	.Lclear_tail

.Lclear_vec:
	vmovdqu	%ymm0, (%r9)			# 4 x 8 bytes = 32 bytes
	addq	$32, %r9
	decq	%r8
	jnz	.Lclear_vec

.Lclear_tail:
	testl	%edx, %edx
	jz	.Lclear_done

.Lclear_tail_loop:
	movq	$0, (%r9)			# scalar zero for the leftover
	addq	$8, %r9
	decl	%edx
	jnz	.Lclear_tail_loop

.Lclear_done:

	# ---------------------------------------------------------------
	# Phase B: hist[data[i]]++ for i = 0 .. n-1
	# (AVX2 has gather but no scatter / vector RMW, so this is scalar.)
	# ---------------------------------------------------------------
	movq	%rdi, %r8
	shrq	$2, %r8				# r8 = qC = n / 4
	andl	$3, %edi			# edi = rC = n % 4
	movq	%rsi, %rax			# rax = read cursor = data

	testq	%r8, %r8
	jz	.Lacc_tail

.Lacc_group:
	movq	(%rax), %r9
	movq	8(%rax), %r10
	movq	16(%rax), %r11			# 4 independent loads
	movq	24(%rax), %rdx
	incq	(%rcx, %r9, 8)			# 4 independent updates
	incq	(%rcx, %r10, 8)
	incq	(%rcx, %r11, 8)
	incq	(%rcx, %rdx, 8)
	addq	$32, %rax
	decq	%r8
	jnz	.Lacc_group

.Lacc_tail:
	testl	%edi, %edi
	jz	.Ldone

.Lacc_tail_loop:
	movq	(%rax), %r9
	incq	(%rcx, %r9, 8)
	addq	$8, %rax
	decl	%edi
	jnz	.Lacc_tail_loop

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
