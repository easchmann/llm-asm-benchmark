	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Arguments (System V ABI):
	# %rdi = n
	# %rsi = a (const unsigned long *)
	# %rdx = counts (long *)

	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# n
	mov	%rsi, %r13		# a
	mov	%rdx, %r14		# counts

	mov	%r13, %rax		# source pointer
	mov	%r14, %rcx		# destination pointer
	mov	%r12, %rbx		# loop counter

.Lloop:
	test	%rbx, %rbx
	jle	.Ldone

	mov	(%rax), %r15		# load 64-bit element
	add	$8, %rax		# advance source

	popcnt	%r15, %r15		# count bits in %r15
	movq	%r15, (%rcx)		# store to counts
	add	$8, %rcx		# advance destination

	dec	%rbx
	jmp	.Lloop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size popcount, .-popcount
