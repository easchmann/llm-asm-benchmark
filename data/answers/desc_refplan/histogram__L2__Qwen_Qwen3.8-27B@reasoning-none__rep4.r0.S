	.file	"histogram.S"
	.globl	histogram
	.type	histogram, @function

histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	movq	%rdi, %r8         # r8 = n
	movq	%rsi, %r9         # r9 = data
	movq	%rdx, %r10        # r10 = nbins
	movq	%rcx, %r11        # r11 = hist

	# Clear hist[0..nbins-1]
	movq	$0, %rax          # rax = bin index b
	testq	%r10, %r10
	je	.Lcount_start       # if nbins==0 skip (but problem says >=1, still safe)

.Lclear_loop:
	movq	$0, 8*(%r11, %rax)
	incq	%rax
	cmpq	%r10, %rax
	jl	.Lclear_loop

.Lcount_start:
	# Count: for i = 0; i < n; i++
	movq	$0, %rbx          # rbx = i
	testq	%r8, %r8
	je	.Ldone

.Lcount_loop:
	movq	8*(%r9, %rbx), %rax   # rax = data[i]
	lock incq 8*(%r11, %rax)    # hist[data[i]]++
	incq	%rbx
	cmpq	%r8, %rbx
	jl	.Lcount_loop

.Ldone:
	ret

	.size	histogram, .-histogram
