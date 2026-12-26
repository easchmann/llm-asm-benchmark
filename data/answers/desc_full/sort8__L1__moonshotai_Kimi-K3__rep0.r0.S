	.text
	.globl	sort8
	.type	sort8, @function

# Compare-exchange on signed 64-bit values:
# afterwards  lo = min(lo,hi), hi = max(lo,hi)
# clobbers %rax, flags
.macro CMPSW lo, hi
	mov	\lo, %rax
	cmp	\hi, \lo		# flags from lo - hi
	cmovg	\hi, \lo		# if lo > hi: lo = hi
	cmovg	%rax, \hi		# if lo > hi: hi = old lo
.endm

# void sort8(long n /* rdi */, long *a /* rsi */)
sort8:
	push	%r12
	push	%r13
	push	%r14
	push	%r15

.Lgroup:
	# load the 8 elements of the current group
	mov	0(%rsi),  %r8		# a[0]
	mov	8(%rsi),  %r9		# a[1]
	mov	16(%rsi), %r10		# a[2]
	mov	24(%rsi), %r11		# a[3]
	mov	32(%rsi), %r12		# a[4]
	mov	40(%rsi), %r13		# a[5]
	mov	48(%rsi), %r14		# a[6]
	mov	56(%rsi), %r15		# a[7]

	# --- 8-element sorting network, 19 comparators ---
	CMPSW	%r8,  %r10		# (0,2)
	CMPSW	%r9,  %r11		# (1,3)
	CMPSW	%r12, %r14		# (4,6)
	CMPSW	%r13, %r15		# (5,7)

	CMPSW	%r8,  %r12		# (0,4)
	CMPSW	%r9,  %r13		# (1,5)
	CMPSW	%r10, %r14		# (2,6)
	CMPSW	%r11, %r15		# (3,7)

	CMPSW	%r8,  %r9		# (0,1)
	CMPSW	%r10, %r11		# (2,3)
	CMPSW	%r12, %r13		# (4,5)
	CMPSW	%r14, %r15		# (6,7)

	CMPSW	%r10, %r12		# (2,4)
	CMPSW	%r11, %r13		# (3,5)

	CMPSW	%r9,  %r12		# (1,4)
	CMPSW	%r11, %r14		# (3,6)

	CMPSW	%r9,  %r10		# (1,2)
	CMPSW	%r11, %r12		# (3,4)
	CMPSW	%r13, %r14		# (5,6)
	# --- r8 <= r9 <= ... <= r15 now ---

	# store the sorted group back
	mov	%r8,  0(%rsi)
	mov	%r9,  8(%rsi)
	mov	%r10, 16(%rsi)
	mov	%r11, 24(%rsi)
	mov	%r12, 32(%rsi)
	mov	%r13, 40(%rsi)
	mov	%r14, 48(%rsi)
	mov	%r15, 56(%rsi)

	add	$64, %rsi		# next group
	sub	$8,  %rdi
	jnz	.Lgroup

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
