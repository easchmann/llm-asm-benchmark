	.globl histogram
	.text
	.type histogram, @function

histogram:
	# System V AMD64 ABI:
	# %rdi = n
	# %rsi = data (const long *)
	# %rdx = nbins
	# %rcx = hist (long *)

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = data
	movq	%rcx, %r13		# r13 = hist
	movq	%rdi, %r14		# r14 = n
	movq	%rdx, %r15		# r15 = nbins

	# ---- Zero out hist (nbins * 8 bytes) ----
	pxor	%xmm0, %xmm0

	movq	%r15, %rax
	shlq	$3, %rax		# rax = total bytes = nbins * 8
	shrq	$4, %rax		# rax = number of 16-byte chunks

	movq	%r13, %rbx
.Lzero16:
	testq	%rax, %rax
	jle	.Lzero16_done
	movdqu	%xmm0, (%rbx)
	addq	$16, %rbx
	decq	%rax
	jmp	.Lzero16
.Lzero16_done:

	# Zero remaining bytes (0 or 8)
	movq	%r15, %rax
	shlq	$3, %rax
	andq	$15, %rax

.Lzero_tail:
	testq	%rax, %rax
	jle	.Lmain
	movq	$0, (%rbx)
	addq	$8, %rbx
	subq	$8, %rax
	jmp	.Lzero_tail

	# ---- Main loop: accumulate histogram ----
.Lmain:
	xorl	%eax, %eax		# i = 0 (zero-extends to rax)
	movq	%r14, %rcx
	shrq	$2, %rcx		# rcx = n / 4

.Lbody:
	testq	%rcx, %rcx
	jle	.Ltail
	movq	(%r12, %rax, 8), %rbx
	addq	$1, (%r13, %rbx, 8)
	movq	8(%r12, %rax, 8), %rbx
	addq	$1, (%r13, %rbx, 8)
	movq	16(%r12, %rax, 8), %rbx
	addq	$1, (%r13, %rbx, 8)
	movq	24(%r12, %rax, 8), %rbx
	addq	$1, (%r13, %rbx, 8)
	addq	$4, %rax
	decq	%rcx
	jmp	.Lbody

.Ltail:
	movq	%r14, %rcx
	andq	$3, %rcx		# rcx = n % 4

.Ltail_loop:
	testq	%rcx, %rcx
	jle	.Ldone
	movq	(%r12, %rax, 8), %rbx
	addq	$1, (%r13, %rbx, 8)
	incq	%rax
	decq	%rcx
	jmp	.Ltail_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size histogram, .-histogram
