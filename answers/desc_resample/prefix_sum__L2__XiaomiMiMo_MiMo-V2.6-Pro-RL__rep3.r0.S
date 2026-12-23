# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64:  rdi = n,  rsi = a,  rdx = out
# Computes:        out[i] = a[0] + a[1] + ... + a[i]   (wrapping 64-bit signed math)
#
# Implementation notes:
#   * Each element needs exactly one dependent add to the running total, so the
#     dependency chain inherently runs at 1 cycle/element; a scalar loop with a
#     register-operand add already saturates that limit and keeps total memory
#     traffic at exactly one load + one store per element.
#   * The loop is unrolled 4x to amortize the loop overhead; the scalar loop
#     cleans up the remaining 0..3 elements.
#   * Memory operands are never used for the add (that would insert a load-use
#     latency on the critical chain).

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align 4
prefix_sum:
	xorq	%rax, %rax		# running total = 0
	movq	%rdi, %rcx		# rcx = number of elements left

	cmpq	$4, %rcx
	jb	.Ltail			# n < 4  ->  handle everything in the tail loop

	.p2align 4
.Lloop4:
	movq	  (%rsi), %r8		# rax += a[i]
	addq	  %r8, %rax		# out[i] = running total
	movq	  %rax,   (%rdx)

	movq	 8(%rsi), %r8
	addq	  %r8, %rax
	movq	  %rax,  8(%rdx)

	movq	16(%rsi), %r8
	addq	  %r8, %rax
	movq	  %rax, 16(%rdx)

	movq	24(%rsi), %r8
	addq	  %r8, %rax
	movq	  %rax, 24(%rdx)

	addq	$32, %rsi		# a   += 4
	addq	$32, %rdx		# out += 4
	subq	$4,  %rcx		# left -= 4
	cmpq	$4,  %rcx
	jae	.Lloop4

	testq	%rcx, %rcx		# rcx is now 0, 1, 2 or 3
	jz	.Ldone

	.p2align 4
.Ltail:
	movq	(%rsi), %r8
	addq	%r8, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
