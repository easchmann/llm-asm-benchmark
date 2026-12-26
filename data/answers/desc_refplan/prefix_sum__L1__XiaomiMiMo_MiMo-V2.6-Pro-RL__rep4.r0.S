/* prefix_sum(n, a, out) - inclusive prefix sum of 64-bit signed longs.
 *
 * System V AMD64: rdi = n, rsi = a, rdx = out.
 * The loop is inherently serial (each output depends on the running sum),
 * so a simple scalar loop is used: one load, one add, one store per element.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align 4
prefix_sum:
	xorq	%rax, %rax		# s = 0
	leaq	(%rsi,%rdi,8), %r8	# r8 = end pointer = a + n   (8*n bytes)

	.p2align 4
.Lloop:
	movq	(%rsi), %rcx		# rcx = a[i]
	addq	%rcx, %rax		# s  = s + a[i]
	movq	%rax, (%rdx)		# out[i] = s
	addq	$8, %rsi		# advance a pointer
	addq	$8, %rdx		# advance out pointer
	cmpq	%r8, %rsi		# done when a pointer reaches end
	jb	.Lloop

	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
