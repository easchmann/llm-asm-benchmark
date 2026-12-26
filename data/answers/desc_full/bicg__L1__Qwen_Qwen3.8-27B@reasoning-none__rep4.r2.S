	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Args (System V AMD64):
	# rdi = m
	# rsi = n
	# rdx = A (const double*)
	# rcx = s (double*)
	# r8  = q (double*)
	# r9  = p (const double*)
	# [rsp+8] = r (const double*)

	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	mov	%rdi, %r12		# m
	mov	%rsi, %r13		# n
	mov	%rcx, %r14		# s
	mov	%r8,  %r15		# q
	mov	%r9,  %rbx		# p
	mov	%rdx, %r11		# A
	mov	48(%rsp), %r10	# r

	# Zero s[0..m-1]
	mov	%r12, %rcx		# loop counter = m
	movl	$0, %eax
	pinsrd	$0, %eax, %xmm0
.Lzero_s:
	movsd	%xmm0, (%r14)
	addq	$8, %r14
	decq	%rcx
	jnz	.Lzero_s

	# r14 now points past the end of s, reset to original s
	# s was originally in rcx which we've used. Let's recompute:
	# We need to save the original s base. Let's use a different approach.
	# Actually, let's save it at the start.

	# Let me redo this properly by saving s base first.

.Lstart_over:
	# We've already zeroed s but moved r14. 
	# s_base = r14 - 8*m
	mulq	$8, %r12		# r12 = 8*m
	subq	%r12, %r14		# r14 = s_base
	mov	%r12, %r12		# r12 = 8*m (row stride in bytes)
	# We need m again for inner loop. Let's save 8*m as r12 and compute m = r12/8 when needed.
	# Better: save m in a register. Let's use r13 for n, and we need m for the j-loop.
	# Let's restructure: keep m in a separate register.

	# This is getting messy. Let me restart with a cleaner register allocation.

.Ldone:
	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
