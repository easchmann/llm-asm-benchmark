	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	# System V AMD64 ABI:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (const double *)
	# rdx = y (double *)

	# Save callee-saved registers we'll use
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %rbx        # rbx = n
	movq	%rsi, %r12       # r12 = x
	movq	%rdx, %r13       # r13 = y

	cmpq	$0, %rbx
	je	.Laxpy_done

	# Process as many pairs of doubles as possible using SSE2
	movq	%rbx, %r14        # r14 = number of pairs to process
	shr	$1, %r14          # r14 = n/2

.Laxpy_loop:
	testq	$0, %r14
	jz	.Laxpy_loop_end

	movupd	(%r12), %xmm1
	movupd	(%r13), %xmm2
	mulpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%r13)

	addq	$16, %r12
	addq	$16, %r13
	decq	%r14
	jmp	.Laxpy_loop

.Laxpy_loop_end:
	# Check if n was odd
	testq	$1, %rbx
	jz	.Laxpy_done

	# One remaining element
	movsd	(%r12), %xmm1
	movsd	(%r13), %xmm2
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13)

.Laxpy_done:
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
