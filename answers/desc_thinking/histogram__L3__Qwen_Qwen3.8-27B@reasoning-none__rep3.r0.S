	.text
	.globl histogram
	.type histogram, @function
histogram:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	movq	%rdi, %r15   # n
	movq	%rsi, %r14   # data
	movq	%rdx, %r13   # nbins
	movq	%rcx, %r12   # hist

	# Zero out hist[0..nbins-1]
	# We need to zero nbins * 8 bytes
	movq	%r13, %rbx
	shlq	$3, %rbx       # rbx = nbins * 8
	# Use rep stosb to zero memory
	movq	$0, %rax
	movq	%rbx, %rcx
	lea	(%r12), %rdi
	rep stosb

	# Now iterate through data and count
	movq	$0, %rbx       # index i
	movq	%r14, %rsi     # data pointer (we'll use it to index)
.Lloop:
	cmpq	%r15, %rbx
	je	.Ldone
	movq	(%r14, %rbx, 8), %rax   # data[i]
	# hist[data[i]]++
	movq	%rax, %rdi
	shlq	$3, %rdi
	lea	(%r12, %rdi), %rdi
	lock incl	(%rdi)
	incl	%rbx
	jmp	.Lloop
.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size histogram, .-histogram

	.section .note.GNU-stack,"",%progbits
