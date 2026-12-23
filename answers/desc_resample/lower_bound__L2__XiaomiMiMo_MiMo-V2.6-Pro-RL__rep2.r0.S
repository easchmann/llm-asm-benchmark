	.att_syntax

	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 entry state:
#   rdi = n        (constant for the whole call)
#   rsi = sorted   (constant base of the sorted array)
#   rdx = q        (number of keys, used as loop counter)
#   rcx = keys     (input pointer, advanced by 8 each query)
#   r8  = idx      (output pointer, advanced by 8 each query)
#
# For every key we run a branchless binary search (variant of the
# "halving" search): with a search pointer p and remaining size s we keep the
# invariant that the answer lies in [p, p+s] (in long units).  Each step looks
# at p[half-1], half = s>>1, and either skips the left half or keeps it, then
# replaces s by s-half = (s+1)/2.  The loop ends with s == 1, where the answer
# is exactly  (p - sorted)/8 + (*p < key).

lower_bound:
	push	%rbx

	test	%rdx, %rdx
	je	.Ldone				# q >= 1 by contract; harmless guard

.Lquery:
	mov	(%rcx), %rax			# rax = key
	add	$8, %rcx

	mov	%rsi, %r10			# r10 = p      (search pointer)
	mov	%rdi, %r11			# r11 = s      (range size)
	cmp	$2, %r11
	jb	.Ltail				# n == 1 -> no search step at all

.Lsearch:
	mov	%r11, %rbx
	shr	%rbx				# rbx = half = s >> 1  (>= 1 here)
	cmp	%rax, -8(%r10,%rbx,8)		# flags: p[half-1] - key   (signed)
	lea	(%r10,%rbx,8), %r9		# r9 = p + half
	cmovl	%r9, %r10			# p += half  iff p[half-1] < key
	sub	%rbx, %r11			# s  -= half              (= (s+1)>>1)
	cmp	$2, %r11
	jae	.Lsearch			# continue while s > 1

.Ltail:
	mov	%r10, %r9
	sub	%rsi, %r9
	shr	$3, %r9				# r9 = (p - sorted)/8
	cmp	%rax, (%r10)			# flags: *p - key          (signed)
	lea	1(%r9), %rbx
	cmovl	%rbx, %r9			# r9 += (*p < key)
	mov	%r9, (%r8)
	add	$8, %r8

	dec	%rdx
	jnz	.Lquery

.Ldone:
	pop	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
