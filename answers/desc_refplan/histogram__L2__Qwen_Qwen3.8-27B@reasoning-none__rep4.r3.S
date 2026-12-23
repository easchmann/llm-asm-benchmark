	.file	"histogram.S"
	.globl	histogram
	.type	histogram, @function

histogram:
	# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12       # r12 = n
	movq	%rsi, %r13       # r13 = data
	movq	%rdx, %r14       # r14 = nbins
	movq	%rcx, %r15       # r15 = hist

	# Clear hist[0..nbins-1]
	movq	$0, %rax          # rax = bin index b

.Lclear_loop:
	movq	$0, 8*(%r15, %rax, 1)
	incq	%rax
	cmpq	%r14, %rax
	jl	.Lclear_loop

.Lcount_start:
	# Count: for i = 0; i < n; i++
	movq	$0, %rax          # rax = i

.Lcount_loop:
	movq	8*(%r13, %rax, 1), %rbx   # rbx = data[i]
	incq	8*(%r15, %rbx, 1)         # hist[data[i]]++
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lcount_loop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.size	histogram, .-histogram
