	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# System V arguments:
	#   rdi = n          rsi = data          rdx = nbins          rcx = hist
	#
	# Register usage:
	#   r9  = n
	#   r8  = hist        (base of the counters)
	#   rsi = data        (untouched throughout)
	#   rax = loop index i
	#   rcx = scratch (loaded data value)
	#   r10 = n - 3       (limit for the 4-wide loop)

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
	movq	%r9, %r10
	subq	$3, %r10		# r10 = n - 3
	cmpq	%r10, %rax		# 0 >= n-3  -->  fewer than 4 items
	jge	.Ltail			# (signed compare: fine for n < 4)
	.p2align 4,,15
.Lcount4:
	movq	(%rsi,%rax,8), %rcx	# rcx = data[i]
	incq	(%r8,%rcx,8)		# hist[data[i]]++
	movq	8(%rsi,%rax,8), %rcx	# data[i+1]
	incq	(%r8,%rcx,8)
	movq	16(%rsi,%rax,8), %rcx	# data[i+2]
	incq	(%r8,%rcx,8)
	movq	24(%rsi,%rax,8), %rcx	# data[i+3]
	incq	(%r8,%rcx,8)
	addq	$4, %rax		# i += 4

	cmpq	%r10, %rax		# i < n-3 ?
	jl	.Lcount4

	# ---- 2b) tail: 0..3 remaining elements -----------------------
.Ltail:
	cmpq	%r9, %rax		# i < n ?
	jge	.Ldone
	.p2align 4,,15
.Ltailloop:
	movq	(%rsi,%rax,8), %rcx	# rcx = data[i]
	incq	(%r8,%rcx,8)		# hist[data[i]]++
	addq	$1, %rax		# i++

	cmpq	%r9, %rax		# i < n ?
	jl	.Ltailloop

.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
