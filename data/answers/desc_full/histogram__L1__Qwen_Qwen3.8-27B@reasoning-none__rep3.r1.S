	.file	"histogram.s"
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V x86-64:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist
	#
	# We need to:
	# 1. Zero hist[0..nbins-1]
	# 2. For i in 0..n-1: hist[data[i]]++

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r15		# r15 = data
	movq	%rdx, %r13		# r13 = nbins
	movq	%rcx, %r12		# r12 = hist

	# --- Step 1: Zero out hist[0..nbins-1] ---
	# Zero in 16-byte chunks using SSE2
	movq	%r13, %rax
	imulq	$8, %rax		# rax = total bytes to zero
	pxor	%xmm0, %xmm0
	movq	%r12, %rbx		# rbx = current pointer into hist
.Lzero_loop:
	cmpq	$0, %rax
	je	.Lzero_done
	cmpq	$16, %rax
	jae	.Lzero_chunk
	# Less than 16 bytes remaining, zero byte by byte
	movb	$0, (%rbx)
	addq	$1, %rbx
	subq	$1, %rax
	jmp	.Lzero_loop
.Lzero_chunk:
	movdqu	%xmm0, (%rbx)
	movdqu	%xmm0, 16(%rbx)
	movdqu	%xmm0, 32(%rbx)
	movdqu	%xmm0, 48(%rbx)
	addq	$64, %rbx
	subq	$64, %rax
	jmp	.Lzero_loop
.Lzero_done:
	# rbx now points past hist, but we still have r12 = original hist pointer

	# --- Step 2: Build histogram ---
	movq	$0, %rcx		# rcx = i (loop counter)
	cmpq	%r14, %rcx		# if i >= n, done
	je	.Lhist_done
.Lhist_loop:
	movq	(%r15, %rcx, 8), %rax  # rax = data[i]
	movq	(%r12, %rax, 8), %rdx	# rdx = hist[data[i]]
	addl	$1, %rdx
	movq	%rdx, (%r12, %rax, 8)	# hist[data[i]] = rdx
	addl	$1, %rcx
	cmpq	%r14, %rcx
	jne	.Lhist_loop
.Lhist_done:

	# Restore registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
