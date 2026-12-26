	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# Signature (System V):
	#   void histogram(long n, const long *data, long nbins, long *hist)
	#   rdi = n      rsi = data      rdx = nbins      rcx = hist
	#
	# Register usage afterwards:
	#   r9  = n
	#   r8  = hist          (base of the counters)
	#   rsi = data          (untouched throughout)
	#   rax = loop index i
	#   rcx = scratch (loaded data value)

	movq	%rdi, %r9		# r9 = n
	movq	%rcx, %r8		# r8 = hist  (survives the clear loop)
	movq	%rcx, %rdi		# rdi = hist = destination for stosq
	movq	%rdx, %rcx		# rcx = nbins = repeat count

	# ---- 1) clear hist[0 .. nbins-1] -----------------------------
	xorl	%eax, %eax		# rax = 0 (the value to store)
	cld				# DF = 0 (required by stosq)
	rep	stosq			# zero rcx qwords starting at hist

	# ---- 2) count occurrences ------------------------------------
	xorl	%eax, %eax		# i = 0
	cmpq	%r9, %rax
	jge	.Ldone
	.p2align 4,,15
.Lcount:
	movq	(%rsi,%rax,8), %rcx	# rcx = data[i]
	incq	(%r8,%rcx,8)		# hist[data[i]]++
	incq	%rax			# i++

	movq	(%rsi,%rax,8), %rcx
	incq	(%r8,%rcx,8)
	incq	%rax

	movq	(%rsi,%rax,8), %rcx
	incq	(%r8,%rcx,8)
	incq	%rax

	movq	(%rsi,%rax,8), %rcx
	incq	(%r8,%rcx,8)
	incq	%rax

	cmpq	%r9, %rax		# i < n ?
	jl	.Lcount

.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
