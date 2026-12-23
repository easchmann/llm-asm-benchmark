# sort8(long n, long *a)
# Sorts n longs in-place using a sorting network for 8 elements,
# applied in non-overlapping blocks of 8.
#
# NET[19][2] = {
#   {0,1}, {2,3}, {4,5}, {6,7},
#   {0,2}, {1,3}, {4,6}, {5,7},
#   {1,2}, {5,6},
#   {0,4}, {3,7}, {1,5}, {2,6},
#   {1,4}, {3,6}, {2,4}, {3,5},
#   {3,4}
# }
#
# For each comparator (i,j):
#   if v[i] > v[j], swap them.

	.text
	.globl sort8
	.type sort8, @function
sort8:
	# System V x86-64 calling convention:
	#   rdi = n
	#   rsi = a
	#
	# We'll use:
	#   rax = current block pointer (v = a + g)
	#   rcx = loop counter / temporary
	#   rdx = temporary
	#   r8-r15 = temporaries for comparators
	#
	# Strategy: iterate over blocks of 8 elements.
	# For each block, apply the 19 comparators.

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# rdi = n, rsi = a
	# If n == 0, return immediately
	cmp	$0, %rdi
	je	.Ldone

	mov	%rsi, %rax		# rax = a (base pointer)

.Lblock_loop:
	# rax = v = a + g, points to start of current block of 8
	#
	# Comparator {0,1}
	mov	(%rax), %r8		# v[0]
	mov	8(%rax), %r9		# v[1]
	cmp	%r9, %r8		# if v[0] > v[1]
	jle	.Lc1_done
	mov	%r9, (%rax)		# v[0] = v[1]
	mov	%r8, 8(%rax)		# v[1] = v[0]
.Lc1_done:

	# Comparator {2,3}
	mov	16(%rax), %r8		# v[2]
	mov	24(%rax), %r9		# v[3]
	cmp	%r9, %r8		# if v[2] > v[3]
	jle	.Lc2_done
	mov	%r9, 16(%rax)
	mov	%r8, 24(%rax)
.Lc2_done:

	# Comparator {4,5}
	mov	32(%rax), %r8		# v[4]
	mov	40(%rax), %r9		# v[5]
	cmp	%r9, %r8
	jle	.Lc3_done
	mov	%r9, 32(%rax)
	mov	%r8, 40(%rax)
.Lc3_done:

	# Comparator {6,7}
	mov	48(%rax), %r8		# v[6]
	mov	56(%rax), %r9		# v[7]
	cmp	%r9, %r8
	jle	.Lc4_done
	mov	%r9, 48(%rax)
	mov	%r8, 56(%rax)
.Lc4_done:

	# Comparator {0,2}
	mov	(%rax), %r8		# v[0]
	mov	16(%rax), %r9		# v[2]
	cmp	%r9, %r8
	jle	.Lc5_done
	mov	%r9, (%rax)
	mov	%r8, 16(%rax)
.Lc5_done:

	# Comparator {1,3}
	mov	8(%rax), %r8		# v[1]
	mov	24(%rax), %r9		# v[3]
	cmp	%r9, %r8
	jle	.Lc6_done
	mov	%r9, 8(%rax)
	mov	%r8, 24(%rax)
.Lc6_done:

	# Comparator {4,6}
	mov	32(%rax), %r8		# v[4]
	mov	48(%rax), %r9		# v[6]
	cmp	%r9, %r8
	jle	.Lc7_done
	mov	%r9, 32(%rax)
	mov	%r8, 48(%rax)
.Lc7_done:

	# Comparator {5,7}
	mov	40(%rax), %r8		# v[5]
	mov	56(%rax), %r9		# v[7]
	cmp	%r9, %r8
	jle	.Lc8_done
	mov	%r9, 40(%rax)
	mov	%r8, 56(%rax)
.Lc8_done:

	# Comparator {1,2}
	mov	8(%rax), %r8		# v[1]
	mov	16(%rax), %r9		# v[2]
	cmp	%r9, %r8
	jle	.Lc9_done
	mov	%r9, 8(%rax)
	mov	%r8, 16(%rax)
.Lc9_done:

	# Comparator {5,6}
	mov	40(%rax), %r8		# v[5]
	mov	48(%rax), %r9		# v[6]
	cmp	%r9, %r8
	jle	.Lc10_done
	mov	%r9, 40(%rax)
	mov	%r8, 48(%rax)
.Lc10_done:

	# Comparator {0,4}
	mov	(%rax), %r8		# v[0]
	mov	32(%rax), %r9		# v[4]
	cmp	%r9, %r8
	jle	.Lc11_done
	mov	%r9, (%rax)
	mov	%r8, 32(%rax)
.Lc11_done:

	# Comparator {3,7}
	mov	24(%rax), %r8		# v[3]
	mov	56(%rax), %r9		# v[7]
	cmp	%r9, %r8
	jle	.Lc12_done
	mov	%r9, 24(%rax)
	mov	%r8, 56(%rax)
.Lc12_done:

	# Comparator {1,5}
	mov	8(%rax), %r8		# v[1]
	mov	40(%rax), %r9		# v[5]
	cmp	%r9, %r8
	jle	.Lc13_done
	mov	%r9, 8(%rax)
	mov	%r8, 40(%rax)
.Lc13_done:

	# Comparator {2,6}
	mov	16(%rax), %r8		# v[2]
	mov	48(%rax), %r9		# v[6]
	cmp	%r9, %r8
	jle	.Lc14_done
	mov	%r9, 16(%rax)
	mov	%r8, 48(%rax)
.Lc14_done:

	# Comparator {1,4}
	mov	8(%rax), %r8		# v[1]
	mov	32(%rax), %r9		# v[4]
	cmp	%r9, %r8
	jle	.Lc15_done
	mov	%r9, 8(%rax)
	mov	%r8, 32(%rax)
.Lc15_done:

	# Comparator {3,6}
	mov	24(%rax), %r8		# v[3]
	mov	48(%rax), %r9		# v[6]
	cmp	%r9, %r8
	jle	.Lc16_done
	mov	%r9, 24(%rax)
	mov	%r8, 48(%rax)
.Lc16_done:

	# Comparator {2,4}
	mov	16(%rax), %r8		# v[2]
	mov	32(%rax), %r9		# v[4]
	cmp	%r9, %r8
	jle	.Lc17_done
	mov	%r9, 16(%rax)
	mov	%r8, 32(%rax)
.Lc17_done:

	# Comparator {3,5}
	mov	24(%rax), %r8		# v[3]
	mov	40(%rax), %r9		# v[5]
	cmp	%r9, %r8
	jle	.Lc18_done
	mov	%r9, 24(%rax)
	mov	%r8, 40(%rax)
.Lc18_done:

	# Comparator {3,4}
	mov	24(%rax), %r8		# v[3]
	mov	32(%rax), %r9		# v[4]
	cmp	%r9, %r8
	jle	.Lc19_done
	mov	%r9, 24(%rax)
	mov	%r8, 32(%rax)
.Lc19_done:

	# Next block: rax += 64 (8 * 8 bytes)
	add	$64, %rax
	# Check if we're done: we've processed n/8 blocks
	# Total bytes processed = (rax - original_a) 
	# Original a was in rsi. Let's compare: rax - rsi >= n*8
	mov	%rdi, %rcx
	shl	$3, %rcx		# rcx = n * 8
	mov	%rsi, %r8
	sub	%r8, %rax		# rax = bytes processed so far
	cmp	%rcx, %rax
	jl	.Lblock_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size sort8, .-sort8
