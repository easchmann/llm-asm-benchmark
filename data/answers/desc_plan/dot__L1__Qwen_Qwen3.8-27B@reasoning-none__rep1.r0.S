	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# rdi = n
	# rsi = x
	# rdx = y
	#
	# Set up working registers
	movq	%rsi, %rax		# rax = x pointer
	movq	%rdx, %rcx		# rcx = y pointer
	movq	%rdi, %r8		# r8 = n (remaining count)

	# Zero out the accumulator
	pxor	%xmm0, %xmm0		# s = 0

	# Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
	cmpq	$4, %r8
	jl	.Ltail_loop		# if n < 4, go to tail

	# Load 4 doubles from x and y
	movups	(%rax), %xmm1
	movups	(%rcx), %xmm2

	# Multiply and accumulate
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance pointers and decrement counter
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %r8

	jmp	.Lmain_loop

.Ltail_loop:
	testq	%r8, %r8
	jz	.Ldone		# if n == 0, we're done

	# Scalar tail: process one double at a time
	movsd	(%rax), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %rax
	addq	$8, %rcx
	decq	%r8
	jmp	.Ltail_loop

.Ldone:
	# Return in xmm0
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
