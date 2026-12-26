# sort8: sorts each group of 8 consecutive longs in place.
# void sort8(long n, long *a)   -- n > 0, multiple of 8
#
# Each group is loaded into 8 general-purpose registers and sorted with a
# fixed 19-comparator Batcher odd-even merge sort network. Each comparator is
# branch-free (cmov based), so the data-dependent order never causes branch
# mispredictions.
#
# Register assignment (values):  v0=rax v1=rcx v2=rdx v3=r8
#                                v4=r9  v5=r10 v6=rsi v7=rdi
# Temporary: r11.  Group pointer: rbx.  End pointer: r12 (callee-saved, saved).

	.text
	.globl	sort8
	.type	sort8, @function

# CE lo, hi : afterwards lo = min(lo,hi), hi = max(lo,hi)
	.macro CE lo, hi
	mov	\lo, %r11
	cmp	\hi, \lo		# flags from lo - hi
	cmovg	\hi, \lo		# if lo > hi: lo = hi  (min)
	cmovg	%r11, \hi		# if lo > hi: hi = old lo (max)
	.endm

sort8:
	test	%rdi, %rdi
	jle	.Ldone

	push	%rbx
	push	%r12
	mov	%rsi, %rbx			# p = a
	lea	(%rsi,%rdi,8), %r12		# end = a + n

.Lloop:
	cmp	%r12, %rbx
	jae	.Lexit

	# load one group of 8
	mov	0(%rbx), %rax
	mov	8(%rbx), %rcx
	mov	16(%rbx), %rdx
	mov	24(%rbx), %r8
	mov	32(%rbx), %r9
	mov	40(%rbx), %r10
	mov	48(%rbx), %rsi
	mov	56(%rbx), %rdi

	# Batcher odd-even merge sort network for 8 inputs (19 comparators)
	# layer A
	CE	%rax, %rcx
	CE	%rdx, %r8
	CE	%r9, %r10
	CE	%rsi, %rdi
	# layer B
	CE	%rax, %rdx
	CE	%rcx, %r8
	CE	%r9, %rsi
	CE	%r10, %rdi
	# layer C
	CE	%rcx, %rdx
	CE	%r10, %rsi
	# layer D
	CE	%rax, %r9
	CE	%rcx, %r10
	CE	%rdx, %rsi
	CE	%r8, %rdi
	# layer E
	CE	%rdx, %r9
	CE	%r8, %r10
	# layer F
	CE	%rcx, %rdx
	CE	%r8, %r9
	CE	%r10, %rsi

	# store group back
	mov	%rax, 0(%rbx)
	mov	%rcx, 8(%rbx)
	mov	%rdx, 16(%rbx)
	mov	%r8, 24(%rbx)
	mov	%r9, 32(%rbx)
	mov	%r10, 40(%rbx)
	mov	%rsi, 48(%rbx)
	mov	%rdi, 56(%rbx)

	add	$64, %rbx
	jmp	.Lloop

.Lexit:
	pop	%r12
	pop	%rbx
.Ldone:
	ret

	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
