	.file	"popcount.s"
	.text
	.globl	popcount
	.type	popcount, @function
	.align 16
popcount:
	# System V calling convention (x86-64 Linux)
	# %rdi = n (long)
	# %rsi = a (const unsigned long *)
	# %rdx = counts (long *)

	# We'll use a simple loop, processing one element at a time.
	# Use POPCNT instruction for efficient 64-bit popcount.

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%rcx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r10		# r10 = n
	movq	%rsi, %r11		# r11 = a pointer
	movq	%rdx, %r8		# r8 = counts pointer
	movq	%rsi, %rcx		# rcx = a pointer (for indexed access)
	movq	%rdx, %r9		# r9 = counts pointer (for indexed access)
	movq	$0, %rax		# rax = i = 0

	.Lloop:
	cmpq	%r10, %rax
	jge		.Ldone

	# Load a[i]
	movq	(%r11, %rax, 8), %rbx

	# Count bits
	popcnt	%rbx, %rbx

	# Store to counts[i]
	movq	%rbx, (%r8, %rax, 8)

	# i++
	incl	%rax
	jmp		.Lloop

	.Ldone:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rcx
	popq	%rbx
	popq	%rbp
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
